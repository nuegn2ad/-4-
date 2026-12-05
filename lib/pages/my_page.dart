import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../data/rental_policy.dart';
import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/due_badge.dart';
import '../widgets/status_badge.dart';

class MyPage extends StatelessWidget {
  const MyPage({
    super.key,
    required this.userId,
    required this.onLogout,
    required this.onViewRentals,
    required this.onViewNotifications,
  });

  final String userId;
  final VoidCallback onLogout;
  final VoidCallback onViewRentals;
  final VoidCallback onViewNotifications;

  Future<void> _editName(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _NameDialog(userId: userId),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이름을 변경했습니다.')),
      );
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(userId: userId),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('비밀번호를 변경했습니다.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = rentalStore.userOf(userId);
    final name = user?.name ?? '';
    final mine = rentalStore.rentals
        .where((r) => r.studentId == userId)
        .toList();

    int count(bool Function(RentalRecord) test) => mine.where(test).length;

    final pending = count((r) => r.status == RentalStatus.pending);
    final reserved = count((r) => r.status == RentalStatus.reserved);
    final renting = count((r) => r.status == RentalStatus.renting);
    final overdue = count((r) => r.status == RentalStatus.overdue);
    final returned = count((r) => r.status == RentalStatus.returned);
    final rejected = count((r) => r.status == RentalStatus.rejected);

    // 반납 일정 (대여중, 연체, 예약 확정) - 반납일이 빠른 순
    final schedule = mine.where((r) => dueInfoFor(r) != null).toList()
      ..sort((a, b) => a.returnDate.compareTo(b.returnDate));

    // 최근 활동 3건
    final recent = mine.reversed.take(3).toList();

    // 가장 많이 신청한 물품 (취소, 반려 제외)
    final itemCounts = <String, int>{};
    for (final r in mine) {
      if (r.stage == RentalStage.cancelled || r.stage == RentalStage.rejected) {
        continue;
      }
      itemCounts[r.itemName] = (itemCounts[r.itemName] ?? 0) + 1;
    }
    var favorite = '-';
    var best = 0;
    itemCounts.forEach((key, value) {
      if (value > best) {
        best = value;
        favorite = key;
      }
    });

    final unread = rentalStore.unreadCount(userId);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── 프로필 ──
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.primarySoft,
                  child: Text(
                    name.isNotEmpty ? name.substring(0, 1) : '?',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? '이름 없음' : name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('학번 $userId',
                          style: const TextStyle(color: Colors.black54)),
                      if (user != null)
                        Text(
                          '가입일 ${formatDate(user.createdAt)}',
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '이름 변경',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editName(context),
                ),
              ],
            ),
          ),
        ),

        // ── 연체 경고 ──
        if (overdue > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.dangerDark),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.dangerDark,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '연체 중인 물품이 $overdue건 있습니다. 반납하기 전에는 새로 신청할 수 없습니다.',
                    style: const TextStyle(
                      color: AppColors.dangerDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // ── 반납 일정 ──
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '반납 일정',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (schedule.isEmpty)
                  const Text(
                    '현재 대여 중이거나 예정된 물품이 없습니다.',
                    style: TextStyle(color: Colors.black54),
                  ),
                for (final r in schedule)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r.itemName} ${r.quantity}개',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DueBadge(dueInfoFor(r)!),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),

        // ── 활동 요약 ──
        Row(
          children: [
            Expanded(
              child: _StatTile(label: '누적 신청', value: '${mine.length}건'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(label: '반납 완료', value: '$returned건'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(label: '자주 빌린 물품', value: favorite),
            ),
          ],
        ),
        const SizedBox(height: 4),

        // ── 현황 ──
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '내 대여 현황',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _Row(label: '승인 대기', value: pending),
                _Row(label: '예약 확정', value: reserved),
                _Row(label: '대여중', value: renting),
                _Row(
                  label: '연체',
                  value: overdue,
                  color: overdue > 0 ? AppColors.dangerDark : null,
                ),
                _Row(label: '반납 완료', value: returned),
                _Row(label: '반려됨', value: rejected),
              ],
            ),
          ),
        ),

        // ── 최근 활동 ──
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '최근 활동',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onViewRentals,
                      child: const Text('전체 보기'),
                    ),
                  ],
                ),
                if (recent.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '아직 신청한 내역이 없습니다.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                for (final r in recent)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r.itemName} ${r.quantity}개',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '신청일 ${formatDate(r.requestedAt)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        StatusBadge(r.status),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),

        // ── 알림 ──
        Card(
          child: ListTile(
            leading: unread > 0
                ? Badge.count(
                    count: unread,
                    child: const Icon(Icons.notifications),
                  )
                : const Icon(Icons.notifications_none),
            title: const Text('알림'),
            subtitle: Text(
              unread > 0 ? '읽지 않은 알림이 $unread건 있습니다.' : '새 알림이 없습니다.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onViewNotifications,
          ),
        ),

        // ── 계정 설정 ──
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('비밀번호 변경'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _changePassword(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout, color: AppColors.danger),
                title: const Text(
                  '로그아웃',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: onLogout,
              ),
            ],
          ),
        ),

        // ── 대여 규칙 ──
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '대여 규칙',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text('· 최대 ${RentalPolicy.maxDays}일까지 대여할 수 있습니다.'),
                Text(
                  '· 오늘부터 ${RentalPolicy.maxAdvanceDays}일 뒤까지 예약할 수 있습니다.',
                ),
                Text(
                  '· 동시에 최대 ${RentalPolicy.maxActivePerStudent}건까지 진행할 수 있습니다.',
                ),
                const Text('· 한 번에 전체 수량의 절반까지 신청할 수 있습니다.'),
                const Text('· 연체 중에는 새로 신청할 수 없습니다.'),
                const Text('· 승인 후에도 대여 시작일 전에는 취소할 수 있습니다.'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.color});

  final String label;
  final int value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            '$value건',
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }
}

/// 이름 변경 창
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.userId});

  final String userId;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final controller =
      TextEditingController(text: rentalStore.nameOf(widget.userId));
  bool busy = false;
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;

    final err = rentalStore.validateName(controller.text);
    if (err != null) {
      setState(() => error = err);
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });
    final result = await authService.updateName(widget.userId, controller.text);
    if (!mounted) return;

    if (result != null) {
      setState(() {
        busy = false;
        error = result;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('이름 변경'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: '이름'),
            onSubmitted: (_) => _save(),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(busy ? '저장 중...' : '저장'),
        ),
      ],
    );
  }
}

/// 비밀번호 변경 창
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.userId});

  final String userId;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final currentCtrl = TextEditingController();
  final nextCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    currentCtrl.dispose();
    nextCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
    });
    final result = await authService.changePassword(
      widget.userId,
      currentCtrl.text,
      nextCtrl.text,
      confirmCtrl.text,
    );
    if (!mounted) return;

    if (result != null) {
      setState(() {
        busy = false;
        error = result;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('비밀번호 변경'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '현재 비밀번호'),
            ),
            TextField(
              controller: nextCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: '새 비밀번호 (6자 이상)'),
            ),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(labelText: '새 비밀번호 확인'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(busy ? '변경 중...' : '변경'),
        ),
      ],
    );
  }
}