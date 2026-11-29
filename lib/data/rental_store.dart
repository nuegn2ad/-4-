import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/rental_item.dart';
import '../models/rental_record.dart';
import '../utils/date_format.dart';
import 'accounts.dart';
import 'initial_items.dart';
import 'notifications.dart';
import 'rental_policy.dart';

/// 앱 전체에서 공유하는 물품/대여/알림 데이터 저장소
class RentalStore extends ChangeNotifier {
  static const _storageKey = 'rental_store_v2';

  final List<RentalItem> items = createInitialItems();
  final List<RentalRecord> rentals = [];
  final List<AppNotification> notifications = [];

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
      '$studentId · ${item.name} $quantity개 · '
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
      '${record.studentId} · ${record.itemName} ${record.quantity}개',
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

  /// 신청 거절 (사유 포함)
  bool reject(RentalRecord record, String reason) {
    if (record.stage != RentalStage.pending) return false;

    final text = reason.trim().isEmpty ? '사유가 입력되지 않았습니다.' : reason.trim();
    record.stage = RentalStage.rejected;
    record.rejectReason = text;
    record.decidedAt = DateTime.now();
    _notify(
      record.studentId,
      '예약이 거절되었습니다',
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

  /// 시연용: 모든 데이터를 처음 상태로 되돌립니다.
  Future<void> resetAll() async {
    items
      ..clear()
      ..addAll(createInitialItems());
    rentals.clear();
    notifications.clear();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _save();
  }
}

final rentalStore = RentalStore();