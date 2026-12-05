import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({
    super.key,
    required this.userId,
    this.showAppBar = false,
  });

  final String userId;

  /// 따로 열었을 때(관리자) true로 두면 상단 바가 붙습니다.
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rentalStore,
      builder: (context, _) {
        final list = rentalStore.notificationsFor(userId);

        final body = list.isEmpty
            ? const Center(child: Text('새 알림이 없습니다.'))
            : Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => rentalStore.readAll(userId),
                      child: const Text('모두 읽음'),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final n = list[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            onTap: () => rentalStore.readNotification(n),
                            leading: Icon(
                              n.read
                                  ? Icons.notifications_none
                                  : Icons.notifications_active,
                              color: n.read
                                  ? AppColors.muted
                                  : AppColors.primary,
                            ),
                            title: Text(
                              n.title,
                              style: TextStyle(
                                fontWeight: n.read
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${n.body}\n${formatDateTime(n.createdAt)}',
                              ),
                            ),
                            isThreeLine: true,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );

        if (!showAppBar) return body;
        return Scaffold(
          appBar: AppBar(title: const Text('알림')),
          body: body,
        );
      },
    );
  }
}