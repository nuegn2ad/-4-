/// Signed-in user (student or admin)
class AppUser {
  AppUser({
    this.uid = '',
    required this.studentId,
    required this.name,
    this.role = 'student',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Firebase Authentication uid
  final String uid;
  final String studentId;
  String name;

  /// 'student' or 'admin'
  final String role;
  final DateTime createdAt;

  bool get isAdmin => role == 'admin';
}
