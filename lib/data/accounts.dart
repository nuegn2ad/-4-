import '../models/app_user.dart';

/// 관리자 계정 (Firebase 콘솔에서 admin@jinuri.app 으로 직접 만듭니다)
const adminId = 'admin';
const adminEmail = 'admin@jinuri.app';

/// 관리자를 부를 때 쓰는 이름 (알림, 기록의 사용자 값)
const adminName = '관리자';

/// 학번을 Firebase 로그인용 이메일로 바꿉니다. 예: 2026001 → 2026001@jinuri.app
String emailFor(String id) => '${id.trim()}@jinuri.app';

// ───────── 아래는 서버 없이 실행할 때(테스트, 오프라인)만 쓰는 값 ─────────

const localAdminPassword = 'admin123';

const localStudentPasswords = {
  '2026001': '1234',
  '2026002': '1234',
  '2026003': '1234',
};

/// 서버 없이 실행할 때 처음부터 들어 있는 학생
List<AppUser> createInitialUsers() {
  return [
    AppUser(
      uid: 'local-2026001',
      studentId: '2026001',
      name: '김민준',
      createdAt: DateTime(2026, 3, 2),
    ),
    AppUser(
      uid: 'local-2026002',
      studentId: '2026002',
      name: '이서연',
      createdAt: DateTime(2026, 3, 2),
    ),
    AppUser(
      uid: 'local-2026003',
      studentId: '2026003',
      name: '박지호',
      createdAt: DateTime(2026, 3, 3),
    ),
  ];
}