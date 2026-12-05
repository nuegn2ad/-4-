import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../widgets/confirm_dialog.dart';
import 'admin_history_page.dart';
import 'notifications_page.dart';

class AdminMyPage extends StatelessWidget {
  const AdminMyPage({
    super.key,
    required this.userId,
    required this.onLogout,
  });

  final String userId;
  final VoidCallback onLogout;

  Future<void> _reset(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: '시연 데이터 초기화',
      message: '모든 신청 내역, 알림, 물품 변경 내용이 처음 상태로 돌아갑니다.\n'
          '가입한 학생 계정은 그대로 남습니다.\n'
          '이 작업은 되돌릴 수 없습니다. 계속할까요?',
      confirmText: '초기화',
      danger: true,
    );
    if (!ok || !context.mounted) return;

    try {
      await rentalStore.resetDemo();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('데이터를 초기화했습니다.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('초기화하지 못했습니다. 권한과 네트워크를 확인해 주세요.')),
      );
    }
  }

  Future<void> _loadSample(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: '샘플 데이터 불러오기',
      message: '현재 신청 내역, 알림, 물품이 지워지고 시연용 샘플 데이터로 바뀝니다.\n'
          '샘플의 학생(2026001~2026003)이 가입되어 있으면 이름이 함께 표시됩니다.\n'
          '계속할까요?',
      confirmText: '불러오기',
    );
    if (!ok || !context.mounted) return;

    try {
      await rentalStore.loadSample();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('샘플 데이터를 불러왔습니다.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('불러오지 못했습니다. 권한과 네트워크를 확인해 주세요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = rentalStore.rentals.length;
    final pending =
        rentalStore.countWhere((r) => r.stage == RentalStage.pending);
    final out = rentalStore.countWhere((r) => r.isOut);
    final overdue =
        rentalStore.countWhere((r) => r.status == RentalStatus.overdue);
    final returned =
        rentalStore.countWhere((r) => r.stage == RentalStage.returned);
    final unread = rentalStore.unreadCount(userId);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(
                    Icons.admin_panel_settings,
                    size: 32,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '관리자',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text('총학생회 운영진', style: TextStyle(color: Colors.black54)),
                  ],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '운영 현황',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _StatRow(
                  label: '가입한 학생',
                  value: rentalStore.users.length,
                  unit: '명',
                ),
                _StatRow(label: '총 신청 건수', value: total),
                _StatRow(label: '승인 대기', value: pending),
                _StatRow(label: '대여 중', value: out),
                _StatRow(
                  label: '연체',
                  value: overdue,
                  color: overdue > 0 ? AppColors.dangerDark : null,
                ),
                _StatRow(label: '반납 완료', value: returned),
              ],
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: unread > 0
                    ? Badge.count(
                        count: unread,
                        child: const Icon(Icons.notifications),
                      )
                    : const Icon(Icons.notifications_none),
                title: const Text('알림'),
                subtitle: const Text('새 신청과 취소 알림을 확인합니다.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          NotificationsPage(userId: userId, showAppBar: true),
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('전체 이력'),
                subtitle: const Text('반납, 반려, 취소된 기록까지 모두 봅니다.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AdminHistoryPage()),
                  );
                },
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '시연 도구',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  '발표 전에 모든 상태(연체, 대여중, 반려 등)를 한 번에 보여 줄 수 있습니다.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _loadSample(context),
                    icon: const Icon(Icons.dataset_outlined),
                    label: const Text('시연용 샘플 데이터 불러오기'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _reset(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                    ),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('시연 데이터 초기화'),
                  ),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout, color: AppColors.danger),
            title: const Text(
              '로그아웃',
              style: TextStyle(color: AppColors.danger),
            ),
            onTap: onLogout,
          ),
        ),
      ],
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.label,
    required this.value,
    this.color,
    this.unit = '건',
  });

  final String label;
  final int value;
  final Color? color;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            '$value$unit',
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }
}