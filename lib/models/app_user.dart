/// 가입한 학생 계정
class AppUser {
  AppUser({
    required this.studentId,
    required this.name,
    required this.password,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String studentId;
  String name;
  String password;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'studentId': studentId,
        'name': name,
        'password': password,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      studentId: json['studentId'] as String,
      name: json['name'] as String,
      password: json['password'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
