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
import 'rental_policy.dart';

/// 앱 전체에서 공유하는 계정/물품/대여/알림 데이터 저장소
class RentalStore extends ChangeNotifier {
  static const _storageKey = 'rental_store_v3';

  final List<AppUser> users = createInitialUsers();
  final List<RentalItem> items = createInitialItems();
  final List<RentalRecord> rentals = [];
  final List<AppNotification> notifications = [];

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
    return u == null ? id : '${u.name} ($id)';
  }

  /// 로그인 확인: 맞으면 계정을, 틀리면 null
  AppUser? authenticate(String id, String password) {
    final u = userOf(id.trim());
    if (u != null && u.password == password) return u;
    return null;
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
    if (password.length < 4) return '비밀번호는 4자 이상 입력해 주세요.';
    if (password != passwordConfirm) return '비밀번호 확인이 일치하지 않습니다.';
    return null;
  }

  /// 회원가입 (실패하면 null)
  AppUser? signUp({
    required String studentId,
    required String name,
    required String password,
    required String passwordConfirm,
  }) {
    final error = validateSignUp(
      studentId: studentId,
      name: name,
      password: password,
      passwordConfirm: passwordConfirm,
    );
    if (error != null) return null;

    final user = AppUser(
      studentId: studentId.trim(),
      name: name.trim(),
      password: password,
    );
    users.add(user);
    notifyListeners();
    return user;
  }

  /// 비밀번호 변경 (성공하면 null, 실패하면 안내 문구)
  String? changePassword(
    String id,
    String current,
    String next,
    String confirm,
  ) {
    final u = userOf(id);
    if (u == null) return '계정을 찾을 수 없습니다.';
    if (u.password != current) return '현재 비밀번호가 맞지 않습니다.';
    if (next.length < 4) return '새 비밀번호는 4자 이상 입력해 주세요.';
    if (next == current) return '현재 비밀번호와 다른 비밀번호를 입력해 주세요.';
    if (next != confirm) return '새 비밀번호 확인이 일치하지 않습니다.';

    u.password = next;
    notifyListeners();
    return null;
  }

  void updateName(String id, String name) {
    final u = userOf(id);
    if (u == null) return;
    u.name = name.trim();
    notifyListeners();
  }

  // ───────── 기간별 재고 계산 ─────────

  /// 특정 날짜에 점유 중인 수량
  int usedOn(RentalItem item, DateTime day) {
    var used = 0;
    for (final r in rentals) {
      if (r.item != item || !r.occupiesStock) continue;
      if (!day.isBefore(r.startDate) && !day.isAfter(r.occupiedUntil)) {
        used += r.quantity;
      }
    }
    return used;
  }

  /// 선택한 기간(시작~반납) 동안 신청 가능한 수량
  int availableFor(RentalItem item, DateTime start, DateTime end) {
    final last = dateOnly(end);
    var maxUsed = 0;
    for (var d = dateOnly(start); !d.isAfter(last); d = addDays(d, 1)) {
      final used = usedOn(item, d);
      if (used > maxUsed) maxUsed = used;
    }
    final left = item.total - maxUsed;
    return left < 0 ? 0 : left;
  }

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

  // ───────── 학생 기능 ─────────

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
    _notify(
      adminName,
      '새 예약 신청이 들어왔습니다',
      '${displayName(studentId)} · ${item.name} $quantity개 · '
          '${formatDate(startDate)} ~ ${formatDate(returnDate)}',
    );
    notifyListeners();
    return record;
  }

  /// 신청 취소 (승인 대기, 또는 승인됐지만 시작일 전)
  bool cancelRequest(RentalRecord record) {
    if (!record.canCancel) return false;

    final wasApproved = record.stage == RentalStage.approved;
    record.stage = RentalStage.cancelled;
    _notify(
      adminName,
      wasApproved ? '확정된 예약이 취소되었습니다' : '예약 신청이 취소되었습니다',
      '${displayName(record.studentId)} · '
          '${record.itemName} ${record.quantity}개',
    );
    notifyListeners();
    return true;
  }

  // ───────── 관리자 기능 ─────────

  /// 신청 승인
  bool approve(RentalRecord record) {
    if (record.stage != RentalStage.pending) return false;

    record.stage = RentalStage.approved;
    record.decidedAt = DateTime.now();
    _notify(
      record.studentId,
      '예약이 승인되었습니다',
      '${record.itemName} ${record.quantity}개 · '
          '${formatDate(record.startDate)} ~ ${formatDate(record.returnDate)}',
    );
    notifyListeners();
    return true;
  }

  /// 신청 반려 (사유 포함)
  bool reject(RentalRecord record, String reason) {
    if (record.stage != RentalStage.pending) return false;

    final text = reason.trim().isEmpty ? '사유가 입력되지 않았습니다.' : reason.trim();
    record.stage = RentalStage.rejected;
    record.rejectReason = text;
    record.decidedAt = DateTime.now();
    _notify(
      record.studentId,
      '예약이 반려되었습니다',
      '${record.itemName} ${record.quantity}개 · 사유: $text',
    );
    notifyListeners();
    return true;
  }

  /// 반납 처리
  bool processReturn(RentalRecord record) {
    if (record.stage != RentalStage.approved || !record.isOut) return false;

    record.stage = RentalStage.returned;
    record.returnedAt = DateTime.now();
    _notify(
      record.studentId,
      '반납이 완료되었습니다',
      '${record.itemName} ${record.quantity}개 반납이 처리되었습니다.',
    );
    notifyListeners();
    return true;
  }

  // ───────── 물품 관리 ─────────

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
    if (rentals.any((r) => r.item == item && r.occupiesStock)) return false;
    rentals.removeWhere((r) => r.item == item);
    items.remove(item);
    notifyListeners();
    return true;
  }

  bool hasHistory(RentalItem item) => rentals.any((r) => r.item == item);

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

  void _notify(String userId, String title, String body) {
    notifications.add(
      AppNotification(userId: userId, title: title, body: body),
    );
  }

  // ───────── 통계 ─────────

  int countWhere(bool Function(RentalRecord) test) =>
      rentals.where(test).length;

  // ───────── 저장 / 불러오기 ─────────

  Map<String, dynamic> _toJson() => {
        'users': [for (final u in users) u.toJson()],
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

      final loadedUsers = <AppUser>[
        for (final e in (data['users'] as List? ?? []))
          AppUser.fromJson(e as Map<String, dynamic>),
      ];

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

      users
        ..clear()
        ..addAll(loadedUsers.isEmpty ? createInitialUsers() : loadedUsers);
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

  // ───────── 시연용 ─────────

  /// 모든 데이터를 처음 상태로 되돌립니다. (가입한 계정도 삭제)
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

  /// 시연용 샘플 데이터: 모든 상태(승인 대기, 예약 확정, 대여중 D-5/D-2/D-1,
  /// 연체, 반납완료, 반려, 취소)가 한 번에 보이도록 채웁니다.
  /// 날짜는 오늘 기준으로 계산하므로 언제 불러와도 같은 상태가 됩니다.
  void loadSampleData() {
    final today = dateOnly(DateTime.now());

    users
      ..clear()
      ..addAll(createInitialUsers());
    items
      ..clear()
      ..addAll(createInitialItems());
    rentals.clear();
    notifications.clear();

    RentalItem itemOf(String name) => items.firstWhere((i) => i.name == name);
    DateTime day(int offset) => addDays(today, offset);

    void add(
      String name,
      int quantity,
      String student,
      int start,
      int end,
      RentalStage stage, {
      int requestedDaysAgo = 1,
      String reason = '',
    }) {
      final requestedAt =
          DateTime.now().subtract(Duration(days: requestedDaysAgo));
      final decided = stage == RentalStage.approved ||
          stage == RentalStage.rejected ||
          stage == RentalStage.returned;

      rentals.add(
        RentalRecord(
          item: itemOf(name),
          quantity: quantity,
          startDate: day(start),
          returnDate: day(end),
          studentId: student,
          stage: stage,
          requestedAt: requestedAt,
          decidedAt: decided ? requestedAt : null,
          returnedAt: stage == RentalStage.returned
              ? day(end).add(const Duration(hours: 15))
              : null,
          rejectReason: reason,
        ),
      );
    }

    void note(String userId, String title, String body, int hoursAgo) {
      notifications.add(
        AppNotification(
          userId: userId,
          title: title,
          body: body,
          createdAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
        ),
      );
    }

    const approved = RentalStage.approved;

    // 김민준 (2026001)
    add('농구공', 2, '2026001', -12, -9, RentalStage.returned,
        requestedDaysAgo: 14);
    add('축구공', 1, '2026001', -2, 1, approved, requestedDaysAgo: 3); // D-1
    add('천막', 1, '2026001', 2, 4, RentalStage.pending, requestedDaysAgo: 0);
    add('빔프로젝터', 1, '2026001', 1, 2, RentalStage.rejected,
        requestedDaysAgo: 2, reason: '재고가 부족합니다.');

    // 이서연 (2026002)
    add('빔프로젝터', 1, '2026002', -6, -3, approved,
        requestedDaysAgo: 8); // 연체
    add('삼각대', 1, '2026002', -1, 2, approved, requestedDaysAgo: 2); // D-2
    add('팀조끼', 5, '2026002', 3, 5, approved, requestedDaysAgo: 1); // 예약 확정
    add('공학용 계산기', 1, '2026002', 5, 6, RentalStage.cancelled,
        requestedDaysAgo: 1);

    // 박지호 (2026003)
    add('셔틀콕', 4, '2026003', 1, 3, RentalStage.pending, requestedDaysAgo: 0);
    add('배구공', 2, '2026003', -1, 5, approved, requestedDaysAgo: 2); // D-5
    add('실험가운', 3, '2026003', -9, -6, RentalStage.returned,
        requestedDaysAgo: 11);

    note(adminName, '새 예약 신청이 들어왔습니다',
        '박지호 (2026003) · 셔틀콕 4개', 1);
    note(adminName, '새 예약 신청이 들어왔습니다',
        '김민준 (2026001) · 천막 1개', 2);
    note('2026001', '예약이 반려되었습니다', '빔프로젝터 1개 · 사유: 재고가 부족합니다.', 20);
    note('2026001', '예약이 승인되었습니다', '축구공 1개', 60);
    note('2026002', '연체 안내', '빔프로젝터 반납 예정일이 3일 지났습니다. 바로 반납해 주세요.', 5);
    note('2026003', '반납이 완료되었습니다', '실험가운 3개 반납이 처리되었습니다.', 150);

    notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _save();
  }
}

final rentalStore = RentalStore();