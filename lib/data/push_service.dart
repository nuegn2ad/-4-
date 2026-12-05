import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// 웹 푸시용 공개 키 (Firebase 콘솔 > 프로젝트 설정 > 클라우드 메시징 > 웹 푸시 인증서)
/// 공개 키라서 코드에 있어도 괜찮습니다. 비공개 키나 서비스 계정 파일은 절대 넣지 마세요.
const _vapidKey =
    'BKrUHUENYHYBGTis9QjAuu-BoVdJNuQd2hQep4wCxDeY9pP4kkhUH4UahXKO0jdhOZX8NpFcEVPicY2BhSXc-uI';

/// 이 기기의 푸시 주소(토큰)를 서버에 등록하고 해제합니다.
/// 서버(Cloud Functions)는 알림이 생길 때 이 주소로 푸시를 보냅니다.
class PushService {
  String? _token;
  String? _userKey;
  StreamSubscription<String>? _refreshSub;

  CollectionReference<Map<String, dynamic>> get _tokens =>
      FirebaseFirestore.instance.collection('fcmTokens');

  /// 로그인한 뒤에 호출합니다. 실패해도 앱 사용에는 영향이 없습니다.
  Future<void> register(String userKey) async {
    try {
      final messaging = FirebaseMessaging.instance;

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('알림 권한 상태: ${settings.authorizationStatus}');
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      final token = kIsWeb
          ? await messaging.getToken(vapidKey: _vapidKey)
          : await messaging.getToken();
      if (token == null) return;
      debugPrint('FCM 토큰: $token');

      _userKey = userKey;
      await _save(token);

      await _refreshSub?.cancel();
      _refreshSub = messaging.onTokenRefresh.listen((newToken) async {
        final old = _token;
        if (old != null && old != newToken) {
          try {
            await _tokens.doc(old).delete();
          } catch (_) {}
        }
        await _save(newToken);
      });
    } catch (e) {
      debugPrint('푸시 알림 등록 실패: $e');
    }
  }

  Future<void> _save(String token) async {
    final key = _userKey;
    if (key == null) return;
    _token = token;
    await _tokens.doc(token).set({
      'userId': key,
      'token': token,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// 로그아웃할 때 호출합니다. (로그인 상태에서 지워야 규칙을 통과합니다.)
  Future<void> unregister() async {
    try {
      await _refreshSub?.cancel();
      _refreshSub = null;
      final token = _token;
      if (token != null) {
        await _tokens.doc(token).delete();
      }
    } catch (e) {
      debugPrint('푸시 알림 해제 실패: $e');
    }
    _token = null;
    _userKey = null;
  }
}

final pushService = PushService();