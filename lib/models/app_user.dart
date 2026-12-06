/// 로그인한 사용자 (학생 또는 관리자)
class AppUser {
  AppUser({
    this.uid = '',
    required this.studentId,
    required this.name,
    this.role = 'student',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Firebase 인증 고유 번호
  final String uid;
  final String studentId;
  String name;

  /// 'student' 또는 'admin'
  final String role;
  final DateTime createdAt;

  bool get isAdmin => role == 'admin';
}