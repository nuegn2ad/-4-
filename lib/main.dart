import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/auth_service.dart';
import 'data/rental_store.dart';
import 'firebase_options.dart';

/// 앱이 꺼져 있거나 백그라운드일 때 메시지를 받으면 실행됩니다.
/// (알림 문구는 서버가 보내는 notification 값으로 시스템이 직접 표시합니다.)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  debugPrint('백그라운드 알림 수신: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    authService.remote = true;
    rentalStore.persistLocally = false;

    // 웹에서는 지원되지 않으므로 앱(안드로이드)에서만 등록합니다.
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(
        firebaseMessagingBackgroundHandler,
      );
    }
  } catch (e) {
    // 서버에 연결하지 못하면 앱 안에서만 동작하는 방식으로 실행합니다.
    debugPrint('Firebase 초기화 실패, 서버 없이 실행합니다: $e');
    authService.remote = false;
    await rentalStore.load();
  }

  runApp(const RentalApp());
}