import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/rental_item.dart';
import '../models/rental_record.dart';
import '../utils/date_format.dart';
import 'accounts.dart';
import 'initial_items.dart';
import 'notifications.dart';
import 'rental_backend.dart';
import 'rental_policy.dart';

/// 앱 전체에서 공유하는 계정/물품/대여/알림 데이터
///
/// - backend가 없으면(테스트, 오프라인) 앱 안에서만 처리하고 브라우저에 저장합니다.
/// - backend가 있으면(Firebase) 서버에 저장하고 실시간으로 받아 옵니다.
class RentalStore extends ChangeNotifier {
  static const _storageKey = 'rental_store_v4';

  final List<AppUser> users = createInitialUsers();
  final List<RentalItem> items = createInitialItems();
  final List<RentalRecord> rentals = [];
  final List<AppNotification> notifications = [];

  RentalBackend? backend;

  /// 브라우저에 저장할지 (서버를 쓸 때는 false)
  bool persistLocally = true;

  /// 서버에서 처음 데이터를 받아 오는 중인지
  bool loading = false;

  /// 서버 연결 오류 안내 문구
  String? syncError;

  // ───────── 서버 연결 ─────────

  void attachBackend(RentalBackend b, AppUser user) {
    backend?.stop();
    backend = b;
    persistLocally = false;
    loading = true;
    syncError = null;
    users.clear();
    items.clear();
    rentals.clear();
    notifications.clear();
    notifyListeners();
    b.start(user);
  }

  void detachBackend() {
    final b = backend;
    if (b == null) return;
    b.stop();
    backend = null;
    loading = false;
    syncError = null;
    users.clear();
    items.clear();
    rentals.clear();
    notifications.clear();
    notifyListeners();
  }

  void setSyncState({bool? loading, String? error}) {
    if (loading != null) this.loading = loading;
    syncError = error;
    notifyListeners();
  }

  /// 서버에서 받은 데이터로 목록이 바뀐 뒤 화면을 다시 그리게 합니다.
  void refresh() => notifyListeners();

  // ───────── 계정 ─────────

  AppUser? userOf(String id) {
    for (final u in users) {
      if (u.studentId == id) return u;
    }
    return null;
  }

  /// 이름 (없으면 빈 문자열)
  String nameOf(String id) => userOf(id)?.name ?? '';

  /// '김민준 (2026001)' 형태 (이름을 모르면 학번만)
  String displayName(String id) {
    final u = userOf(id);
    if (u == null || u.name.isEmpty) return id;
    return '${u.name} ($id)';
  }

  String? validateName(String name) {
    final n = name.trim();
    if (n.length < 2 || n.length > 10) return '이름은 2~10자로 입력해 주세요.';
    return null;
  }

  String? validateSignUp({
    required String studentId,
    required String name,
    required String password,
    required String passwordConfirm,
  }) {
    final id = studentId.trim();

    final nameError = validateName(name);
    if (nameError != null) return nameError;
    if (!RegExp(r'^\d{7,10}$').hasMatch(id)) {
      return '학번은 숫자 7~10자리로 입력해 주세요.';
    }
    if (id == adminId || userOf(id) != null) return '이미 가입된 학번입니다.';
    if (password.length < 6) return '비밀번호는 6자 이상 입력해 주세요.';
    if (password != passwordConfirm) return '비밀번호 확인이 일치하지 않습니다.';
    return null;
  }

  /// 서버 없이 쓸 때의 이름 변경
  void updateName(String id, String name) {
    final u = userOf(id);
    if (u == null) return;
    u.name = name.trim();
    notifyListeners();
  }

  // ───────── 기간별 재고 계산 ─────────

  /// 주어진 신청 목록 기준으로 특정 날짜에 점유 중인 수량
  int usedOnIn(Iterable<RentalRecord> records, RentalItem item, DateTime day) {
    var used = 0;
    for (final r in records) {
      if (r.item.id != item.id || !r.occupiesStock) continue;
      if (!day.isBefore(r.startDate) && !day.isAfter(r.occupiedUntil)) {
        used += r.quantity;
      }
    }
    return used;
  }

  /// 주어진 신청 목록 기준으로 선택한 기간에 신청 가능한 수량
  int availableForIn(
    Iterable<RentalRecord> records,
    RentalItem item,
    DateTime start,
    DateTime end, {
    int? total,
  }) {
    final last = dateOnly(end);
    var maxUsed = 0;
    for (var d = dateOnly(start); !d.isAfter(last); d = addDays(d, 1)) {
      final used = usedOnIn(records, item, d);
      if (used > maxUsed) maxUsed = used;
    }
    final left = (total ?? item.total) - maxUsed;
    return left < 0 ? 0 : left;
  }

  int usedOn(RentalItem item, DateTime day) => usedOnIn(rentals, item, day);

  int availableFor(RentalItem item, DateTime start, DateTime end) =>
      availableForIn(rentals, item, start, end);

  /// 오늘 기준 남은 수량
  int currentAvailable(RentalItem item) {
    final today = dateOnly(DateTime.now());
    return availableFor(item, today, today);
  }

  /// 앞으로 400일 동안 가장 많이 신청된 수량 (전체 수량을 줄일 때 확인용)
  int peakCommitted(RentalItem item) {
    final today = dateOnly(DateTime.now());
    final limit = addDays(today, 400);
    var peak = 0;
    for (var d = today; !d.isAfter(limit); d = addDays(d, 1)) {
      final used = usedOn(item, d);
      if (used > peak) peak = used;
    }
    return peak;
  }

  // ───────── 신청 검증 ─────────

  /// 문제가 있으면 안내 문구를, 없으면 null을 돌려줍니다.
  String? validateRequest({
    required RentalItem item,
    required int quantity,
    required DateTime startDate,
    required DateTime returnDate,
    required String studentId,
  }) {
    if (studentId == adminName) {
      return '관리자 계정으로는 예약할 수 없습니다. 학생 계정을 사용해 주세요.';
    }

    final today = dateOnly(DateTime.now());

    if (startDate.isBefore(today)) {
      return '대여 시작일은 오늘 이후여야 합니다.';
    }
    if (!returnDate.isAfter(startDate)) {
      return '반납 예정일은 대여 시작일 이후여야 합니다.';
    }
    final days = returnDate.difference(startDate).inDays;
    if (days > RentalPolicy.maxDays) {
      return '최대 ${RentalPolicy.maxDays}일까지 대여할 수 있습니다.';
    }
    if (quantity < 1) {
      return '수량을 선택해 주세요.';
    }

    final maxQty = RentalPolicy.maxQuantity(item);
    if (quantity > maxQty) {
      return '이 물품은 한 번에 최대 $maxQty개까지 신청할 수 있습니다.';
    }

    final mine = rentals.where((r) => r.studentId == studentId);
    if (mine.any((r) => r.status == RentalStatus.overdue)) {
      return '연체 중인 물품이 있어 신청할 수 없습니다. 먼저 반납해 주세요.';
    }
    final active = mine.where((r) => r.occupiesStock).length;
    if (active >= RentalPolicy.maxActivePerStudent) {
      return '진행 중인 신청/대여는 최대 ${RentalPolicy.maxActivePerStudent}건입니다.';
    }

    final available = availableFor(item, startDate, returnDate);
    if (quantity > available) {
      return available == 0
          ? '선택한 기간에는 신청 가능한 수량이 없습니다. 다른 날짜를 선택해 주세요.'
          : '선택한 기간에 신청 가능한 수량은 $available개입니다.';
    }
    return null;
  }

  // ───────── 알림 문구 ─────────

  AppNotification _newRequestNote(
    String studentId,
    RentalItem item,
    int quantity,
    DateTime start,
    DateTime end,
  ) {
    return AppNotification(
      userId: adminName,
      title: '새 예약 신청이 들어왔습니다',
      body: '${displayName(studentId)} · ${item.name} $quantity개 · '
          '${formatDate(start)} ~ ${formatDate(end)}',
    );
  }

  AppNotification _cancelNote(RentalRecord r) {
    final wasApproved = r.stage == RentalStage.approved;
    return AppNotification(
      userId: adminName,
      title: wasApproved ? '확정된 예약이 취소되었습니다' : '예약 신청이 취소되었습니다',
      body: '${displayName(r.studentId)} · ${r.itemName} ${r.quantity}개',
    );
  }

  AppNotification _approveNote(RentalRecord r) {
    return AppNotification(
      userId: r.studentId,
      title: '예약이 승인되었습니다',
      body: '${r.itemName} ${r.quantity}개 · '
          '${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
    );
  }

  String _reasonText(String reason) =>
      reason.trim().isEmpty ? '사유가 입력되지 않았습니다.' : reason.trim();

  AppNotification _rejectNote(RentalRecord r, String reasonText) {
    return AppNotification(
      userId: r.studentId,
      title: '예약이 반려되었습니다',
      body: '${r.itemName} ${r.quantity}개 · 사유: $reasonText',
    );
  }

  AppNotification _returnNote(RentalRecord r) {
    return AppNotification(
      userId: r.studentId,
      title: '반납이 완료되었습니다',
      body: '${r.itemName} ${r.quantity}개 반납이 처리되었습니다.',
    );
  }

  // ───────── 화면에서 쓰는 처리 (서버 또는 로컬로 자동 선택) ─────────

  /// 예약 신청
  Future<RequestResult> submitRequest({
    required RentalItem item,
    required int quantity,
    required DateTime startDate,
    required DateTime returnDate,
    required String studentId,
  }) async {
    final error = validateRequest(
      item: item,
      quantity: quantity,
      startDate: startDate,
      returnDate: returnDate,
      studentId: studentId,
    );
    if (error != null) return RequestResult(error: error);

    final b = backend;
    if (b == null) {
      final r = requestRental(
        item: item,
        quantity: quantity,
        startDate: startDate,
        returnDate: returnDate,
        studentId: studentId,
      );
      return r == null
          ? const RequestResult(error: '신청할 수 없습니다. 입력 내용을 확인해 주세요.')
          : RequestResult(record: r);
    }

    return b.createRental(
      item: item,
      quantity: quantity,
      startDate: startDate,
      returnDate: returnDate,
      studentId: studentId,
      note: _newRequestNote(studentId, item, quantity, startDate, returnDate),
    );
  }

  /// 신청 취소 (승인 대기, 또는 승인됐지만 시작일 전)
  Future<bool> cancel(RentalRecord r) async {
    if (!r.canCancel) return false;
    final b = backend;
    if (b == null) return cancelRequest(r);
    return b.cancelRental(r, _cancelNote(r));
  }

  Future<bool> approveRequest(RentalRecord r) async {
    if (r.stage != RentalStage.pending) return false;
    final b = backend;
    if (b == null) return approve(r);
    return b.approveRental(r, _approveNote(r));
  }

  Future<bool> rejectRequest(RentalRecord r, String reason) async {
    if (r.stage != RentalStage.pending) return false;
    final b = backend;
    if (b == null) return reject(r, reason);
    final text = _reasonText(reason);
    return b.rejectRental(r, text, _rejectNote(r, text));
  }

  Future<bool> returnItem(RentalRecord r) async {
    if (r.stage != RentalStage.approved || !r.isOut) return false;
    final b = backend;
    if (b == null) return processReturn(r);
    return b.returnRental(r, _returnNote(r));
  }

  Future<void> saveNewItem(RentalItem item) async {
    final b = backend;
    if (b == null) {
      addItem(item);
      return;
    }
    await b.addItem(item);
  }

  Future<void> saveItem(
    RentalItem item, {
    required String name,
    required String description,
    required int total,
    required String note,
  }) async {
    final b = backend;
    if (b == null) {
      updateItem(
        item,
        name: name,
        description: description,
        total: total,
        note: note,
      );
      return;
    }
    await b.updateItem(
      RentalItem(
        id: item.id,
        name: name.trim(),
        description: description.trim(),
        total: total,
        icon: item.icon,
        note: note.trim(),
      ),
    );
  }

  /// 진행 중인 신청이 있으면 삭제하지 않고 false
  Future<bool> deleteItem(RentalItem item) async {
    if (rentals.any((r) => r.item.id == item.id && r.occupiesStock)) {
      return false;
    }
    final b = backend;
    if (b == null) return removeItem(item);
    return b.removeItem(item);
  }

  Future<void> readNotification(AppNotification n) async {
    if (n.read) return;
    final b = backend;
    if (b == null) {
      markRead(n);
      return;
    }
    await b.markRead(n);
  }

  Future<void> readAll(String userId) async {
    final b = backend;
    if (b == null) {
      markAllRead(userId);
      return;
    }
    await b.markAllRead(userId);
  }

  Future<void> resetDemo() async {
    final b = backend;
    if (b == null) {
      await resetAll();
      return;
    }
    await b.resetAll();
  }

  Future<void> loadSample() async {
    final b = backend;
    if (b == null) {
      loadSampleData();
      return;
    }
    await b.loadSample(_sampleRentals(), _sampleNotes());
  }

  // ───────── 로컬 처리 (서버 없이 쓸 때, 테스트) ─────────

  /// 예약 신청: '승인 대기' 상태로 등록합니다. (실패하면 null)
  RentalRecord? requestRental({
    required RentalItem item,
    required int quantity,
    required DateTime startDate,
    required DateTime returnDate,
    required String studentId,
  }) {
    final error = validateRequest(
      item: item,
      quantity: quantity,
      startDate: startDate,
      returnDate: returnDate,
      studentId: studentId,
    );
    if (error != null) return null;

    final record = RentalRecord(
      item: item,
      quantity: quantity,
      startDate: startDate,
      returnDate: returnDate,
      studentId: studentId,
    );
    rentals.add(record);
    notifications.add(
      _newRequestNote(studentId, item, quantity, startDate, returnDate),
    );
    notifyListeners();
    return record;
  }

  /// 신청 취소 (승인 대기, 또는 승인됐지만 시작일 전)
  bool cancelRequest(RentalRecord record) {
    if (!record.canCancel) return false;

    notifications.add(_cancelNote(record));
    record.stage = RentalStage.cancelled;
    notifyListeners();
    return true;
  }

  /// 신청 승인
  bool approve(RentalRecord record) {
    if (record.stage != RentalStage.pending) return false;

    record.stage = RentalStage.approved;
    record.decidedAt = DateTime.now();
    notifications.add(_approveNote(record));
    notifyListeners();
    return true;
  }

  /// 신청 반려 (사유 포함)
  bool reject(RentalRecord record, String reason) {
    if (record.stage != RentalStage.pending) return false;

    final text = _reasonText(reason);
    record.stage = RentalStage.rejected;
    record.rejectReason = text;
    record.decidedAt = DateTime.now();
    notifications.add(_rejectNote(record, text));
    notifyListeners();
    return true;
  }

  /// 반납 처리
  bool processReturn(RentalRecord record) {
    if (record.stage != RentalStage.approved || !record.isOut) return false;

    record.stage = RentalStage.returned;
    record.returnedAt = DateTime.now();
    notifications.add(_returnNote(record));
    notifyListeners();
    return true;
  }

  // ───────── 물품 관리 (검증, 로컬 처리) ─────────

  String? validateItemName(String name, {RentalItem? except}) {
    final n = name.trim();
    if (n.isEmpty) return '물품 이름을 입력해 주세요.';
    if (items.any((i) => i != except && i.name == n)) {
      return '이미 같은 이름의 물품이 있습니다.';
    }
    return null;
  }

  String? validateTotal(RentalItem? item, int? total) {
    if (total == null || total < 0) return '전체 수량은 0 이상의 숫자로 입력해 주세요.';
    if (item != null) {
      final peak = peakCommitted(item);
      if (total < peak) {
        return '이미 신청된 수량(최대 $peak개)보다 적게 줄일 수 없습니다.';
      }
    }
    return null;
  }

  void addItem(RentalItem item) {
    items.add(item);
    notifyListeners();
  }

  void updateItem(
    RentalItem item, {
    required String name,
    required String description,
    required int total,
    required String note,
  }) {
    item.name = name.trim();
    item.description = description.trim();
    item.total = total;
    item.note = note.trim();
    notifyListeners();
  }

  /// 진행 중인 신청이 있으면 삭제하지 않고 false를 돌려줍니다.
  bool removeItem(RentalItem item) {
    if (rentals.any((r) => r.item.id == item.id && r.occupiesStock)) {
      return false;
    }
    rentals.removeWhere((r) => r.item.id == item.id);
    items.remove(item);
    notifyListeners();
    return true;
  }

  bool hasHistory(RentalItem item) => rentals.any((r) => r.item.id == item.id);

  // ───────── 알림 ─────────

  List<AppNotification> notificationsFor(String userId) {
    final list = notifications.where((n) => n.userId == userId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  int unreadCount(String userId) =>
      notifications.where((n) => n.userId == userId && !n.read).length;

  void markRead(AppNotification n) {
    if (n.read) return;
    n.read = true;
    notifyListeners();
  }

  void markAllRead(String userId) {
    for (final n in notifications) {
      if (n.userId == userId) n.read = true;
    }
    notifyListeners();
  }

  // ───────── 통계 ─────────

  int countWhere(bool Function(RentalRecord) test) =>
      rentals.where(test).length;

  // ───────── 시연용 샘플 ─────────

  /// 모든 상태가 한 번에 보이도록 만든 샘플 신청 (날짜는 오늘 기준)
  List<SampleRental> _sampleRentals() {
    const approved = RentalStage.approved;
    return const [
      // 김민준 (2026001)
      SampleRental(
        itemName: '농구공',
        quantity: 2,
        studentId: '2026001',
        startOffset: -12,
        endOffset: -9,
        stage: RentalStage.returned,
        requestedDaysAgo: 14,
      ),
      SampleRental(
        itemName: '축구공',
        quantity: 1,
        studentId: '2026001',
        startOffset: -2,
        endOffset: 1,
        stage: approved,
        requestedDaysAgo: 3,
      ), // 반납 D-1
      SampleRental(
        itemName: '천막',
        quantity: 1,
        studentId: '2026001',
        startOffset: 2,
        endOffset: 4,
        stage: RentalStage.pending,
        requestedDaysAgo: 0,
      ),
      SampleRental(
        itemName: '빔프로젝터',
        quantity: 1,
        studentId: '2026001',
        startOffset: 1,
        endOffset: 2,
        stage: RentalStage.rejected,
        requestedDaysAgo: 2,
        reason: '재고가 부족합니다.',
      ),
      // 이서연 (2026002)
      SampleRental(
        itemName: '빔프로젝터',
        quantity: 1,
        studentId: '2026002',
        startOffset: -6,
        endOffset: -3,
        stage: approved,
        requestedDaysAgo: 8,
      ), // 연체
      SampleRental(
        itemName: '삼각대',
        quantity: 1,
        studentId: '2026002',
        startOffset: -1,
        endOffset: 2,
        stage: approved,
        requestedDaysAgo: 2,
      ), // 반납 D-2
      SampleRental(
        itemName: '팀조끼',
        quantity: 5,
        studentId: '2026002',
        startOffset: 3,
        endOffset: 5,
        stage: approved,
        requestedDaysAgo: 1,
      ), // 예약 확정
      SampleRental(
        itemName: '공학용 계산기',
        quantity: 1,
        studentId: '2026002',
        startOffset: 5,
        endOffset: 6,
        stage: RentalStage.cancelled,
        requestedDaysAgo: 1,
      ),
      // 박지호 (2026003)
      SampleRental(
        itemName: '셔틀콕',
        quantity: 4,
        studentId: '2026003',
        startOffset: 1,
        endOffset: 3,
        stage: RentalStage.pending,
        requestedDaysAgo: 0,
      ),
      SampleRental(
        itemName: '배구공',
        quantity: 2,
        studentId: '2026003',
        startOffset: -1,
        endOffset: 5,
        stage: approved,
        requestedDaysAgo: 2,
      ), // 반납 D-5
      SampleRental(
        itemName: '실험가운',
        quantity: 3,
        studentId: '2026003',
        startOffset: -9,
        endOffset: -6,
        stage: RentalStage.returned,
        requestedDaysAgo: 11,
      ),
    ];
  }

  List<AppNotification> _sampleNotes() {
    AppNotification note(
      String userId,
      String title,
      String body,
      int hoursAgo,
    ) {
      return AppNotification(
        userId: userId,
        title: title,
        body: body,
        createdAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
      );
    }

    return [
      note(adminName, '새 예약 신청이 들어왔습니다', '박지호 (2026003) · 셔틀콕 4개', 1),
      note(adminName, '새 예약 신청이 들어왔습니다', '김민준 (2026001) · 천막 1개', 2),
      note('2026001', '예약이 반려되었습니다', '빔프로젝터 1개 · 사유: 재고가 부족합니다.', 20),
      note('2026001', '예약이 승인되었습니다', '축구공 1개', 60),
      note('2026002', '연체 안내', '빔프로젝터 반납 예정일이 3일 지났습니다. 바로 반납해 주세요.', 5),
      note('2026003', '반납이 완료되었습니다', '실험가운 3개 반납이 처리되었습니다.', 150),
    ];
  }

  /// 서버 없이 쓸 때의 샘플 데이터 불러오기
  void loadSampleData() {
    users
      ..clear()
      ..addAll(createInitialUsers());
    items
      ..clear()
      ..addAll(createInitialItems());
    rentals.clear();
    notifications.clear();

    for (final s in _sampleRentals()) {
      final item = items.firstWhere((i) => i.name == s.itemName);
      rentals.add(
        RentalRecord(
          item: item,
          quantity: s.quantity,
          startDate: s.startDate,
          returnDate: s.returnDate,
          studentId: s.studentId,
          stage: s.stage,
          requestedAt: s.requestedAt,
          decidedAt: s.decided ? s.requestedAt : null,
          returnedAt: s.returnedAt,
          rejectReason: s.reason,
        ),
      );
    }
    notifications.addAll(_sampleNotes());
    notifyListeners();
  }

  /// 서버 없이 쓸 때 모든 데이터를 처음 상태로 되돌립니다.
  Future<void> resetAll() async {
    users
      ..clear()
      ..addAll(createInitialUsers());
    items
      ..clear()
      ..addAll(createInitialItems());
    rentals.clear();
    notifications.clear();
    notifyListeners();
  }

  // ───────── 브라우저 저장 (서버 없이 쓸 때) ─────────

  Map<String, dynamic> _toJson() => {
        'items': [
          for (final i in items)
            {
              'name': i.name,
              'description': i.description,
              'total': i.total,
              'note': i.note,
              'icon': itemIconChoices.indexOf(i.icon),
            },
        ],
        'rentals': [
          for (final r in rentals)
            {
              'item': r.item.name,
              'quantity': r.quantity,
              'startDate': r.startDate.toIso8601String(),
              'returnDate': r.returnDate.toIso8601String(),
              'studentId': r.studentId,
              'stage': r.stage.name,
              'requestedAt': r.requestedAt.toIso8601String(),
              'decidedAt': r.decidedAt?.toIso8601String(),
              'returnedAt': r.returnedAt?.toIso8601String(),
              'rejectReason': r.rejectReason,
            },
        ],
        'notifications': [for (final n in notifications) n.toJson()],
      };

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;

      final data = jsonDecode(raw) as Map<String, dynamic>;

      final loadedItems = <RentalItem>[
        for (final e in data['items'] as List)
          RentalItem(
            name: e['name'] as String,
            description: e['description'] as String,
            total: e['total'] as int,
            note: (e['note'] as String?) ?? '',
            icon: _iconFromIndex((e['icon'] as int?) ?? -1),
          ),
      ];

      final byName = {for (final i in loadedItems) i.name: i};
      final loadedRentals = <RentalRecord>[];
      for (final e in data['rentals'] as List) {
        final item = byName[e['item']];
        if (item == null) continue;
        loadedRentals.add(
          RentalRecord(
            item: item,
            quantity: e['quantity'] as int,
            startDate: DateTime.parse(e['startDate'] as String),
            returnDate: DateTime.parse(e['returnDate'] as String),
            studentId: e['studentId'] as String,
            stage: RentalStage.values.byName(e['stage'] as String),
            requestedAt: DateTime.parse(e['requestedAt'] as String),
            decidedAt: e['decidedAt'] == null
                ? null
                : DateTime.parse(e['decidedAt'] as String),
            returnedAt: e['returnedAt'] == null
                ? null
                : DateTime.parse(e['returnedAt'] as String),
            rejectReason: (e['rejectReason'] as String?) ?? '',
          ),
        );
      }

      final loadedNotifications = <AppNotification>[
        for (final e in (data['notifications'] as List? ?? []))
          AppNotification.fromJson(e as Map<String, dynamic>),
      ];

      items
        ..clear()
        ..addAll(loadedItems);
      rentals
        ..clear()
        ..addAll(loadedRentals);
      notifications
        ..clear()
        ..addAll(loadedNotifications);
    } catch (e, stack) {
      debugPrint('저장된 데이터를 불러오지 못했습니다: $e');
      debugPrint('$stack');
    }
  }

  IconData _iconFromIndex(int index) {
    if (index >= 0 && index < itemIconChoices.length) {
      return itemIconChoices[index];
    }
    return Icons.inventory_2_outlined;
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_toJson()));
    } catch (e) {
      debugPrint('데이터를 저장하지 못했습니다: $e');
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (persistLocally) _save();
  }
}

final rentalStore = RentalStore();