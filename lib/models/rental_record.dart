import 'rental_item.dart';

/// 저장되는 처리 단계 (관리자 처리에 따라 바뀜)
enum RentalStage { pending, approved, rejected, cancelled, returned }

/// 화면에 보여 주는 상태 (날짜에 따라 자동 계산)
enum RentalStatus {
  pending,
  reserved,
  renting,
  overdue,
  returned,
  rejected,
  cancelled,
}

extension RentalStatusLabel on RentalStatus {
  String get label {
    switch (this) {
      case RentalStatus.pending:
        return '승인 대기';
      case RentalStatus.reserved:
        return '예약 확정';
      case RentalStatus.renting:
        return '대여중';
      case RentalStatus.overdue:
        return '연체';
      case RentalStatus.returned:
        return '반납완료';
      case RentalStatus.rejected:
        return '반려됨';
      case RentalStatus.cancelled:
        return '취소됨';
    }
  }
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

class RentalRecord {
  RentalRecord({
    this.id = '',
    required this.item,
    required this.quantity,
    required this.startDate,
    required this.returnDate,
    required this.studentId,
    this.stage = RentalStage.pending,
    DateTime? requestedAt,
    this.decidedAt,
    this.returnedAt,
    this.rejectReason = '',
  }) : requestedAt = requestedAt ?? DateTime.now();

  /// 서버 문서 ID (로컬 모드에서는 빈 문자열)
  final String id;

  final RentalItem item;
  int quantity;
  DateTime startDate;
  DateTime returnDate;
  String studentId;
  RentalStage stage;
  final DateTime requestedAt;

  /// 승인 또는 반려된 시각
  DateTime? decidedAt;

  /// 반납 처리된 시각
  DateTime? returnedAt;

  /// 반려 사유
  String rejectReason;

  String get itemName => item.name;

  /// 대여 기간(일)
  int get days => returnDate.difference(startDate).inDays;

  /// 재고를 점유하고 있는지 (승인 대기 또는 승인됨)
  bool get occupiesStock =>
      stage == RentalStage.pending || stage == RentalStage.approved;

  /// 재고를 점유하는 마지막 날 (연체 중이면 반납될 때까지 계속 점유)
  DateTime get occupiedUntil =>
      status == RentalStatus.overdue ? DateTime(9999, 12, 31) : returnDate;

  /// 학생이 취소할 수 있는지 (승인 대기, 또는 승인됐지만 시작일 전)
  bool get canCancel {
    if (stage == RentalStage.pending) return true;
    if (stage == RentalStage.approved) return _today().isBefore(startDate);
    return false;
  }

  /// 지금 물품이 학생에게 나가 있는지 (대여중 또는 연체)
  bool get isOut {
    final s = status;
    return s == RentalStatus.renting || s == RentalStatus.overdue;
  }

  RentalStatus get status {
    switch (stage) {
      case RentalStage.pending:
        return RentalStatus.pending;
      case RentalStage.rejected:
        return RentalStatus.rejected;
      case RentalStage.cancelled:
        return RentalStatus.cancelled;
      case RentalStage.returned:
        return RentalStatus.returned;
      case RentalStage.approved:
        final today = _today();
        if (today.isAfter(returnDate)) return RentalStatus.overdue;
        if (today.isBefore(startDate)) return RentalStatus.reserved;
        return RentalStatus.renting;
    }
  }

  /// 서버(Firestore)에 저장하는 형태
  Map<String, dynamic> toMap() => {
        'itemId': item.id,
        'quantity': quantity,
        'startDate': startDate.toIso8601String(),
        'returnDate': returnDate.toIso8601String(),
        'studentId': studentId,
        'stage': stage.name,
        'requestedAt': requestedAt.toIso8601String(),
        'decidedAt': decidedAt?.toIso8601String(),
        'returnedAt': returnedAt?.toIso8601String(),
        'rejectReason': rejectReason,
      };

  factory RentalRecord.fromMap(
    String id,
    Map<String, dynamic> m,
    RentalItem item,
  ) {
    DateTime? optional(Object? v) =>
        v == null ? null : DateTime.parse(v as String);

    return RentalRecord(
      id: id,
      item: item,
      quantity: (m['quantity'] as num).toInt(),
      startDate: DateTime.parse(m['startDate'] as String),
      returnDate: DateTime.parse(m['returnDate'] as String),
      studentId: m['studentId'] as String,
      stage: RentalStage.values.byName(m['stage'] as String),
      requestedAt: DateTime.parse(m['requestedAt'] as String),
      decidedAt: optional(m['decidedAt']),
      returnedAt: optional(m['returnedAt']),
      rejectReason: (m['rejectReason'] as String?) ?? '',
    );
  }
}