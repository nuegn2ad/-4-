import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'accounts.dart';
import 'firebase_backend.dart';
import 'push_service.dart';
import 'rental_store.dart';

class AuthResult {
  const AuthResult({this.user, this.error});

  final AppUser? user;
  final String? error;
}

/// 로그인, 회원가입, 비밀번호 변경, 이름 변경
/// remote가 false이면 서버 없이 앱 안에서만 동작합니다. (테스트, 오프라인)
class AuthService {
  /// main.dart에서 Firebase 초기화에 성공하면 true로 바꿉니다.
  bool remote = false;

  final Map<String, String> _localPasswords = Map.of(localStudentPasswords);

  // ───────── 로그인 ─────────

  Future<AuthResult> signIn(String id, String password) async {
    final cleanId = id.trim();
    if (!remote) return _localSignIn(cleanId, password);

    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailFor(cleanId),
        password: password,
      );
      final fbUser = cred.user!;
      final isAdmin = (fbUser.email ?? '').toLowerCase() == adminEmail;

      final AppUser user;
      if (isAdmin) {
        user = AppUser(
          uid: fbUser.uid,
          studentId: adminId,
          name: adminName,
          role: 'admin',
        );
      } else {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(fbUser.uid)
            .get();
        final m = snap.data();
        user = AppUser(
          uid: fbUser.uid,
          studentId: cleanId,
          name: (m?['name'] as String?) ?? '',
          createdAt: DateTime.tryParse((m?['createdAt'] as String?) ?? ''),
        );
      }

      rentalStore.attachBackend(FirebaseBackend(rentalStore), user);

      // 이 기기로 푸시 알림을 받도록 등록 (기다리지 않고 진행)
      pushService.register(isAdmin ? adminName : cleanId);

      return AuthResult(user: user);
    } on FirebaseAuthException catch (e) {
      return AuthResult(error: _signInMessage(e.code));
    } catch (e) {
      debugPrint('로그인 오류: $e');
      return const AuthResult(error: '로그인하지 못했습니다. 네트워크를 확인해 주세요.');
    }
  }

  AuthResult _localSignIn(String id, String password) {
    if (id == adminId && password == localAdminPassword) {
      return AuthResult(
        user: AppUser(
          uid: 'local-admin',
          studentId: adminId,
          name: adminName,
          role: 'admin',
        ),
      );
    }
    if (_localPasswords[id] == password) {
      final u = rentalStore.userOf(id);
      return AuthResult(
        user: u ?? AppUser(uid: 'local-$id', studentId: id, name: ''),
      );
    }
    return const AuthResult(error: '학번 또는 비밀번호를 확인해 주세요.');
  }

  String _signInMessage(String code) {
    switch (code) {
      case 'too-many-requests':
        return '시도가 너무 많습니다. 잠시 후 다시 시도해 주세요.';
      case 'network-request-failed':
        return '네트워크 연결을 확인해 주세요.';
      case 'user-disabled':
        return '사용이 중지된 계정입니다.';
      default:
        return '학번 또는 비밀번호를 확인해 주세요. ($code)';
    }
  }

  Future<void> signOut() async {
    if (remote) {
      // 로그인 상태에서 이 기기의 푸시 등록을 지웁니다.
      await pushService.unregister();
    }

    rentalStore.detachBackend();

    if (remote) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (e) {
        debugPrint('로그아웃 오류: $e');
      }
    }
  }

  // ───────── 회원가입 ─────────

  /// 성공하면 null, 실패하면 안내 문구
  Future<String?> signUp({
    required String studentId,
    required String name,
    required String password,
  }) async {
    final id = studentId.trim();

    if (!remote) {
      if (_localPasswords.containsKey(id)) return '이미 가입된 학번입니다.';
      _localPasswords[id] = password;
      rentalStore.users.add(
        AppUser(uid: 'local-$id', studentId: id, name: name.trim()),
      );
      rentalStore.refresh();
      return null;
    }

    UserCredential? cred;
    try {
      cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: emailFor(id),
        password: password,
      );
      await FirebaseFirestore.instance
          .collection('users')
          .doc(cred.user!.uid)
          .set({
        'studentId': id,
        'name': name.trim(),
        'createdAt': DateTime.now().toIso8601String(),
      });
      await FirebaseAuth.instance.signOut();
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return '이미 가입된 학번입니다.';
        case 'weak-password':
          return '비밀번호는 6자 이상 입력해 주세요.';
        case 'invalid-email':
          return '학번 형식이 올바르지 않습니다.';
        case 'network-request-failed':
          return '네트워크 연결을 확인해 주세요.';
        default:
          return '가입하지 못했습니다. (${e.code})';
      }
    } on FirebaseException catch (e) {
      // 정보 저장에 실패하면 만들어진 계정도 되돌립니다.
      try {
        await cred?.user?.delete();
      } catch (_) {}
      return '가입 정보를 저장하지 못했습니다. (${e.code})';
    } catch (e) {
      debugPrint('가입 오류: $e');
      return '가입하지 못했습니다. 네트워크를 확인해 주세요.';
    }
  }

  // ───────── 계정 관리 ─────────

  /// 성공하면 null, 실패하면 안내 문구
  Future<String?> changePassword(
    String userId,
    String current,
    String next,
    String confirm,
  ) async {
    if (next.length < 6) return '새 비밀번호는 6자 이상 입력해 주세요.';
    if (next == current) return '현재 비밀번호와 다른 비밀번호를 입력해 주세요.';
    if (next != confirm) return '새 비밀번호 확인이 일치하지 않습니다.';

    if (!remote) {
      if (_localPasswords[userId] != current) return '현재 비밀번호가 맞지 않습니다.';
      _localPasswords[userId] = next;
      return null;
    }

    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email;
    if (user == null || email == null) return '로그인 정보를 확인할 수 없습니다.';

    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: current),
      );
      await user.updatePassword(next);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          return '현재 비밀번호가 맞지 않습니다.';
        case 'weak-password':
          return '새 비밀번호는 6자 이상 입력해 주세요.';
        case 'too-many-requests':
          return '시도가 너무 많습니다. 잠시 후 다시 시도해 주세요.';
        default:
          return '비밀번호를 바꾸지 못했습니다. (${e.code})';
      }
    } catch (e) {
      return '비밀번호를 바꾸지 못했습니다. 네트워크를 확인해 주세요.';
    }
  }

  /// 성공하면 null, 실패하면 안내 문구
  Future<String?> updateName(String userId, String name) async {
    if (!remote) {
      rentalStore.updateName(userId, name);
      return null;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return '로그인 정보를 확인할 수 없습니다.';

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'name': name.trim()});
      return null;
    } on FirebaseException catch (e) {
      return '이름을 바꾸지 못했습니다. (${e.code})';
    } catch (e) {
      return '이름을 바꾸지 못했습니다. 네트워크를 확인해 주세요.';
    }
  }
}

final authService = AuthService();