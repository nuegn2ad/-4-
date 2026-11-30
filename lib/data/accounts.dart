import '../models/app_user.dart';

/// 관리자 계정
const adminId = 'admin';
const adminPassword = 'admin123';

/// 관리자를 부를 때 쓰는 이름 (알림, 기록의 사용자 값)
const adminName = '관리자';

/// 처음부터 들어 있는 테스트용 학생 계정
List<AppUser> createInitialUsers() {
  return [
    AppUser(
      studentId: '2026001',
      name: '김민준',
      password: '1234',
      createdAt: DateTime(2026, 3, 2),
    ),
    AppUser(
      studentId: '2026002',
      name: '이서연',
      password: '1234',
      createdAt: DateTime(2026, 3, 2),
    ),
    AppUser(
      studentId: '2026003',
      name: '박지호',
      password: '1234',
      createdAt: DateTime(2026, 3, 3),
    ),
  ];
}