import '../models/app_user.dart';
import '../models/rental_item.dart';
import '../models/rental_record.dart';
import '../utils/date_format.dart';
import 'notifications.dart';

/// 신청 결과: 성공하면 record, 실패하면 error 문구
class RequestResult {
  const RequestResult({this.record, this.error});

  final RentalRecord? record;
  final String? error;
}

/// 시연용 샘플 신청 한 건의 설계도 (날짜는 오늘 기준 +/- 일수)
class SampleRental {
  const SampleRental({
    required this.itemName,
    required this.quantity,
    required this.studentId,
    required this.startOffset,
    required this.endOffset,
    required this.stage,
    this.requestedDaysAgo = 1,
    this.reason = '',
  });

  final String itemName;
  final int quantity;
  final String studentId;
  final int startOffset;
  final int endOffset;
  final RentalStage stage;
  final int requestedDaysAgo;
  final String reason;

  bool get decided =>
      stage == RentalStage.approved ||
      stage == RentalStage.rejected ||
      stage == RentalStage.returned;

  DateTime get requestedAt =>
      DateTime.now().subtract(Duration(days: requestedDaysAgo));

  DateTime get startDate => addDays(dateOnly(DateTime.now()), startOffset);

  DateTime get returnDate => addDays(dateOnly(DateTime.now()), endOffset);

  DateTime? get returnedAt => stage == RentalStage.returned
      ? returnDate.add(const Duration(hours: 15))
      : null;

  /// 서버에 저장하는 문서 형태
  Map<String, dynamic> toDoc(String itemId) => {
        'itemId': itemId,
        'quantity': quantity,
        'startDate': startDate.toIso8601String(),
        'returnDate': returnDate.toIso8601String(),
        'studentId': studentId,
        'stage': stage.name,
        'requestedAt': requestedAt.toIso8601String(),
        'decidedAt': decided ? requestedAt.toIso8601String() : null,
        'returnedAt': returnedAt?.toIso8601String(),
        'rejectReason': reason,
      };
}

/// 서버 저장소가 해야 할 일. (서버 없이 쓸 때는 RentalStore가 직접 처리합니다.)
abstract class RentalBackend {
  /// 로그인한 사용자 기준으로 실시간 구독 시작
  void start(AppUser user);

  /// 구독 종료
  void stop();

  Future<RequestResult> createRental({
    required RentalItem item,
    required int quantity,
    required DateTime startDate,
    required DateTime returnDate,
    required String studentId,
    required AppNotification note,
  });

  Future<bool> cancelRental(RentalRecord record, AppNotification note);

  Future<bool> approveRental(RentalRecord record, AppNotification note);

  Future<bool> rejectRental(
    RentalRecord record,
    String reason,
    AppNotification note,
  );

  Future<bool> returnRental(RentalRecord record, AppNotification note);

  Future<void> addItem(RentalItem item);

  Future<void> updateItem(RentalItem item);

  Future<bool> removeItem(RentalItem item);

  Future<void> markRead(AppNotification n);

  Future<void> markAllRead(String userId);

  Future<void> resetAll();

  Future<void> loadSample(
    List<SampleRental> rentals,
    List<AppNotification> notes,
  );
}