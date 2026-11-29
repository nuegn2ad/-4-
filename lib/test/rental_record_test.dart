import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/models/rental_item.dart';
import '../lib/models/rental_record.dart';
import '../lib/utils/date_format.dart';

void main() {
  final today = dateOnly(DateTime.now());
  final item = RentalItem(
    name: '테스트 물품',
    description: '테스트용',
    total: 3,
    icon: Icons.inventory_2,
  );

  RentalRecord make({
    required int startOffset,
    required int endOffset,
    RentalStage stage = RentalStage.pending,
  }) {
    return RentalRecord(
      item: item,
      quantity: 1,
      startDate: addDays(today, startOffset),
      returnDate: addDays(today, endOffset),
      studentId: '2026001',
      stage: stage,
    );
  }

  group('status 계산', () {
    test('승인 대기 단계는 승인 대기 상태이다', () {
      expect(make(startOffset: 1, endOffset: 2).status, RentalStatus.pending);
    });

    test('승인되고 시작일 전이면 예약 확정이다', () {
      final r = make(startOffset: 2, endOffset: 4, stage: RentalStage.approved);
      expect(r.status, RentalStatus.reserved);
    });

    test('승인되고 기간 안이면 대여중이다', () {
      final r = make(startOffset: 0, endOffset: 2, stage: RentalStage.approved);
      expect(r.status, RentalStatus.renting);
    });

    test('승인되고 반납 예정일이 지났으면 연체이다', () {
      final r =
          make(startOffset: -5, endOffset: -2, stage: RentalStage.approved);
      expect(r.status, RentalStatus.overdue);
    });

    test('반납, 거절, 취소 단계는 각각의 상태가 된다', () {
      expect(
        make(startOffset: 0, endOffset: 1, stage: RentalStage.returned).status,
        RentalStatus.returned,
      );
      expect(
        make(startOffset: 0, endOffset: 1, stage: RentalStage.rejected).status,
        RentalStatus.rejected,
      );
      expect(
        make(startOffset: 0, endOffset: 1, stage: RentalStage.cancelled).status,
        RentalStatus.cancelled,
      );
    });
  });

  group('canCancel (학생 취소 가능 여부)', () {
    test('승인 대기는 취소할 수 있다', () {
      expect(make(startOffset: 0, endOffset: 1).canCancel, isTrue);
    });

    test('승인됐어도 시작일 전이면 취소할 수 있다', () {
      final r = make(startOffset: 2, endOffset: 3, stage: RentalStage.approved);
      expect(r.canCancel, isTrue);
    });

    test('시작일이 오늘이거나 지났으면 취소할 수 없다', () {
      final todayStart =
          make(startOffset: 0, endOffset: 1, stage: RentalStage.approved);
      final pastStart =
          make(startOffset: -1, endOffset: 1, stage: RentalStage.approved);
      expect(todayStart.canCancel, isFalse);
      expect(pastStart.canCancel, isFalse);
    });

    test('반납, 거절, 취소된 건은 취소할 수 없다', () {
      for (final stage in [
        RentalStage.returned,
        RentalStage.rejected,
        RentalStage.cancelled,
      ]) {
        expect(make(startOffset: 5, endOffset: 6, stage: stage).canCancel,
            isFalse);
      }
    });
  });

  group('재고 점유와 대여 기간', () {
    test('승인 대기와 승인됨만 재고를 점유한다', () {
      expect(make(startOffset: 1, endOffset: 2).occupiesStock, isTrue);
      expect(
        make(startOffset: 1, endOffset: 2, stage: RentalStage.approved)
            .occupiesStock,
        isTrue,
      );
      expect(
        make(startOffset: 1, endOffset: 2, stage: RentalStage.returned)
            .occupiesStock,
        isFalse,
      );
      expect(
        make(startOffset: 1, endOffset: 2, stage: RentalStage.rejected)
            .occupiesStock,
        isFalse,
      );
    });

    test('연체 중이면 점유 종료일이 사실상 무기한이 된다', () {
      final overdue =
          make(startOffset: -5, endOffset: -2, stage: RentalStage.approved);
      final normal =
          make(startOffset: 0, endOffset: 2, stage: RentalStage.approved);

      expect(overdue.occupiedUntil, DateTime(9999, 12, 31));
      expect(normal.occupiedUntil, normal.returnDate);
    });

    test('대여중과 연체만 물품이 나가 있는 상태(isOut)이다', () {
      final renting =
          make(startOffset: 0, endOffset: 2, stage: RentalStage.approved);
      final overdue =
          make(startOffset: -5, endOffset: -2, stage: RentalStage.approved);
      final reserved =
          make(startOffset: 2, endOffset: 3, stage: RentalStage.approved);

      expect(renting.isOut, isTrue);
      expect(overdue.isOut, isTrue);
      expect(reserved.isOut, isFalse);
    });

    test('대여 기간(days)은 반납일에서 시작일을 뺀 값이다', () {
      expect(make(startOffset: 1, endOffset: 4).days, 3);
    });
  });
}