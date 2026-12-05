import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/auth_service.dart';
import 'data/rental_store.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    authService.remote = true;
    rentalStore.persistLocally = false;
  } catch (e) {
    // 서버에 연결하지 못하면 앱 안에서만 동작하는 방식으로 실행합니다.
    debugPrint('Firebase 초기화 실패, 서버 없이 실행합니다: $e');
    authService.remote = false;
    await rentalStore.load();
  }

  runApp(const RentalApp());
}