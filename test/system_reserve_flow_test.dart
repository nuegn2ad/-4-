import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/app.dart';
import '../lib/data/rental_store.dart';
import '../lib/models/rental_record.dart';

Future<void> login(WidgetTester tester, String id, String password) async {
  await tester.enterText(find.byType(TextField).at(0), id);
  await tester.enterText(find.byType(TextField).at(1), password);
  await tester.tap(find.text('로그인'));
  await tester.pumpAndSettle();
}

/// 로그아웃 아이콘 → 확인창 → 로그아웃 버튼
Future<void> logout(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.logout));
  await tester.pumpAndSettle();

  // 확인창이 떠야 한다
  expect(find.text('정말 로그아웃 하시겠습니까?'), findsOneWidget);

  await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  testWidgets('유스케이스: 학생이 물품을 예약 신청하고 관리자가 승인한다', (tester) async {
    // 화면이 잘리지 않도록 큰 화면으로 설정
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await rentalStore.resetAll();
    await tester.pumpWidget(const RentalApp());
    await tester.pumpAndSettle();

    // 1) 학생 로그인
    await login(tester, '2026001', '1234');
    expect(find.text('물품 목록'), findsWidgets);

    // 2) 천막 선택 → 상세 → 예약 신청
    await tester.tap(find.text('천막').first);
    await tester.pumpAndSettle();
    expect(find.text('물품 상세 정보'), findsOneWidget);

    await tester.tap(find.text('대여 예약하기'));
    await tester.pumpAndSettle();
    expect(find.text('예약 신청'), findsOneWidget);

    await tester.tap(find.text('예약 신청하기'));
    await tester.pumpAndSettle();

    // 3) 접수 완료 화면: 상태는 '승인 대기'
    expect(find.text('예약 신청이 접수되었습니다!'), findsOneWidget);
    expect(find.text('승인 대기'), findsWidgets);
    expect(rentalStore.rentals.single.stage, RentalStage.pending);

    // 4) 목록으로 돌아가 로그아웃 (확인창 포함)
    await tester.tap(find.text('물품 목록으로'));
    await tester.pumpAndSettle();
    await logout(tester);

    // 5) 관리자 로그인 → 승인 탭
    await login(tester, 'admin', 'admin123');
    await tester.tap(find.text('승인').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('2026001'), findsWidgets);

    // 6) 승인 → 확인 창에서 한 번 더 승인
    await tester.tap(find.widgetWithText(FilledButton, '승인').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '승인').last);
    await tester.pumpAndSettle();

    // 7) 기대 결과: 승인 대기 목록이 비고, 신청이 '승인됨'이 된다
    expect(find.text('승인을 기다리는 신청이 없습니다.'), findsOneWidget);
    expect(rentalStore.rentals.single.stage, RentalStage.approved);
    expect(rentalStore.notificationsFor('2026001').isNotEmpty, isTrue);
  });
}