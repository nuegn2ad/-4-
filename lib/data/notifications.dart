/// 앱 안에서 보여 주는 알림 한 건
class AppNotification {
  AppNotification({
    this.id = '',
    required this.userId,
    required this.title,
    required this.body,
    DateTime? createdAt,
    this.read = false,
  }) : createdAt = createdAt ?? DateTime.now();

  /// 서버 문서 ID (로컬 모드에서는 빈 문자열)
  final String id;

  /// 알림을 받는 사람 (학번 또는 관리자 이름)
  final String userId;
  final String title;
  final String body;
  final DateTime createdAt;
  bool read;

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'read': read,
      };

  factory AppNotification.fromJson(
    Map<String, dynamic> json, {
    String id = '',
  }) {
    return AppNotification(
      id: id,
      userId: json['userId'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      read: (json['read'] as bool?) ?? false,
    );
  }
}