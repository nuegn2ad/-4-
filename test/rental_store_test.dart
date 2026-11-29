import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/data/accounts.dart';
import '../lib/data/rental_store.dart';
import '../lib/models/rental_item.dart';
import '../lib/models/rental_record.dart';
import '../lib/utils/date_format.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  late RentalStore store;
  late RentalItem tent; // 천막: 전체 2개, 한 번에 최대 1개
  late RentalItem shuttle; // 셔틀콕: 전체 12개, 한 번에 최대 6개
  late DateTime today;

  RentalRecord? request(
    RentalItem item, {
    int quantity = 1,
    int startOffset = 1,
    int endOffset = 3,
    String studentId = '2026001',
  }) {
    return store.requestRental(
      item: item,
      quantity: quantity,
      startDate: addDays(today, startOffset),
      returnDate: addDays(today, endOffset),
      studentId: studentId,
    );
  }

  setUp(() {
    store = RentalStore();
    tent = store.items.firstWhere((i) => i.name == '천막');
    shuttle = store.items.firstWhere((i) => i.name == '셔틀콕');
    today = dateOnly(DateTime.now());
  });

  group('기간별 재고 계산', () {
    test('신청하면 같은 기간의 재고만 줄어든다', () {
      expect(request(tent), isNotNull);

      expect(store.availableFor(tent, addDays(today, 1), addDays(today, 3)), 1);
      expect(store.availableFor(tent, addDays(today, 5), addDays(today, 6)), 2);
    });

    test('승인 대기 신청을 취소하면 재고가 복구된다', () {
      final r = request(tent)!;
      expect(store.availableFor(tent, addDays(today, 1), addDays(today, 3)), 1);

      expect(store.cancelRequest(r), isTrue);
      expect(store.availableFor(tent, addDays(today, 1), addDays(today, 3)), 2);
    });

    test('승인 후 반납 처리하면 재고가 복구된다', () {
      final r = request(tent, startOffset: 0, endOffset: 1)!;

      expect(store.approve(r), isTrue);
      expect(r.status, RentalStatus.renting);
      expect(store.availableFor(tent, today, addDays(today, 1)), 1);

      expect(store.processReturn(r), isTrue);
      expect(r.status, RentalStatus.returned);
      expect(store.availableFor(tent, today, addDays(today, 1)), 2);
    });

    test('연체 중인 건은 반납 전까지 재고를 계속 점유한다', () {
      store.rentals.add(
        RentalRecord(
          item: tent,
          quantity: 1,
          startDate: addDays(today, -5),
          returnDate: addDays(today, -2),
          studentId: '2026001',
          stage: RentalStage.approved,
        ),
      );

      expect(store.currentAvailable(tent), 1);
    });
  });

  group('신청 검증 (validateRequest)', () {
    test('관리자 계정으로는 예약할 수 없다', () {
      expect(request(tent, studentId: adminName), isNull);
    });

    test('시작일이 과거이면 신청할 수 없다', () {
      expect(request(tent, startOffset: -1, endOffset: 1), isNull);
    });

    test('반납일이 시작일보다 빠르면 신청할 수 없다', () {
      expect(request(tent, startOffset: 3, endOffset: 3), isNull);
    });

    test('최대 대여 기간(7일)을 넘으면 신청할 수 없다', () {
      expect(request(tent, startOffset: 0, endOffset: 9), isNull);
      expect(request(tent, startOffset: 0, endOffset: 7), isNotNull);
    });

    test('한 번에 신청할 수 있는 최대 수량을 넘으면 신청할 수 없다', () {
      expect(request(tent, quantity: 2), isNull); // 천막은 최대 1개
      expect(request(shuttle, quantity: 7), isNull); // 셔틀콕은 최대 6개
      expect(request(shuttle, quantity: 6), isNotNull);
    });

    test('한 학생이 동시에 3건까지만 신청할 수 있다', () {
      expect(request(shuttle), isNotNull);
      expect(request(shuttle), isNotNull);
      expect(request(shuttle), isNotNull);
      expect(request(shuttle), isNull);
    });

    test('연체 중인 학생은 새로 신청할 수 없다', () {
      store.rentals.add(
        RentalRecord(
          item: tent,
          quantity: 1,
          startDate: addDays(today, -5),
          returnDate: addDays(today, -2),
          studentId: '2026001',
          stage: RentalStage.approved,
        ),
      );

      expect(request(shuttle, studentId: '2026001'), isNull);
      expect(request(shuttle, studentId: '2026002'), isNotNull);
    });

    test('선택한 기간에 재고가 없으면 신청할 수 없다', () {
      expect(request(tent, studentId: '2026001'), isNotNull);
      expect(request(tent, studentId: '2026002'), isNotNull); // 2개 모두 사용
      expect(request(tent, studentId: '2026003'), isNull);
    });
  });

  group('관리자 처리', () {
    test('승인하면 상태가 바뀌고 학생에게 알림이 간다', () {
      final r = request(tent)!;

      expect(store.approve(r), isTrue);
      expect(r.stage, RentalStage.approved);
      expect(store.notificationsFor('2026001').length, 1);
    });

    test('거절하면 사유가 저장되고, 빈 사유는 기본 문구가 들어간다', () {
      final a = request(tent, studentId: '2026001')!;
      final b = request(shuttle, studentId: '2026002')!;

      store.reject(a, '행사와 겹칩니다.');
      store.reject(b, '   ');

      expect(a.rejectReason, '행사와 겹칩니다.');
      expect(b.rejectReason.isNotEmpty, isTrue);
      expect(a.status, RentalStatus.rejected);
    });

    test('이미 처리된 신청은 다시 승인할 수 없다', () {
      final r = request(tent)!;
      store.approve(r);

      expect(store.approve(r), isFalse);
      expect(store.reject(r, '사유'), isFalse);
    });

    test('시작일이 아직 안 된 승인 건은 반납 처리할 수 없다', () {
      final r = request(tent, startOffset: 2, endOffset: 4)!;
      store.approve(r);

      expect(r.status, RentalStatus.reserved);
      expect(store.processReturn(r), isFalse);
    });
  });

  group('물품 관리', () {
    test('이미 신청된 최대 수량보다 전체 수량을 줄일 수 없다', () {
      request(tent); // 1개 신청

      expect(store.validateTotal(tent, 0), isNotNull);
      expect(store.validateTotal(tent, 1), isNull);
      expect(store.validateTotal(tent, -1), isNotNull);
    });

    test('진행 중인 신청이 있으면 물품을 삭제할 수 없다', () {
      final r = request(tent)!;
      expect(store.removeItem(tent), isFalse);

      store.cancelRequest(r);
      expect(store.removeItem(tent), isTrue);
      expect(store.items.contains(tent), isFalse);
    });

    test('같은 이름의 물품은 등록할 수 없다', () {
      expect(store.validateItemName('천막'), isNotNull);
      expect(store.validateItemName(''), isNotNull);
      expect(store.validateItemName('새 물품'), isNull);
    });
  });
}