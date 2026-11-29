import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/status_badge.dart';

class AdminRequestsPage extends StatelessWidget {
  const AdminRequestsPage({super.key});

  Future<void> _approve(BuildContext context, RentalRecord r) async {
    final ok = await showConfirmDialog(
      context,
      title: '예약 승인',
      message: '${r.studentId} 학생의 "${r.itemName}" ${r.quantity}개 신청을 승인할까요?',
      confirmText: '승인',
    );
    if (!ok || !context.mounted) return;

    final done = rentalStore.approve(r);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '승인했습니다.' : '이미 처리된 신청입니다.')),
    );
  }

  Future<void> _reject(BuildContext context, RentalRecord r) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('예약 거절'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.studentId} 학생의 "${r.itemName}" 신청을 거절합니다.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 50,
              decoration: const InputDecoration(
                labelText: '거절 사유',
                hintText: '예: 행사 일정과 겹쳐 대여가 어렵습니다.',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('닫기'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('거절하기'),
          ),
        ],
      ),
    );

    if (reason == null || !context.mounted) return;

    final done = rentalStore.reject(r, reason);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '거절했습니다.' : '이미 처리된 신청입니다.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = rentalStore.rentals
        .where((r) => r.stage == RentalStage.pending)
        .toList()
      ..sort((a, b) => a.requestedAt.compareTo(b.requestedAt));

    if (pending.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('승인을 기다리는 신청이 없습니다.'),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: pending.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '승인 대기 ${pending.length}건 (오래된 신청부터)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          );
        }
        final r = pending[index - 1];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.itemName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    StatusBadge(r.status),
                  ],
                ),
                const SizedBox(height: 8),
                Text('신청자: ${r.studentId}'),
                Text('수량: ${r.quantity}개'),
                Text(
                  '기간: ${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)} (${r.days}일)',
                ),
                Text('신청 시각: ${formatDateTime(r.requestedAt)}'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _reject(context, r),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                        ),
                        child: const Text('거절'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _approve(context, r),
                        child: const Text('승인'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}