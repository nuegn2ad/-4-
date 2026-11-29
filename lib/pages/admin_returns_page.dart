import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/status_badge.dart';

class AdminReturnsPage extends StatelessWidget {
  const AdminReturnsPage({super.key});

  Future<void> _return(BuildContext context, RentalRecord r) async {
    final ok = await showConfirmDialog(
      context,
      title: '반납 처리',
      message: '${r.studentId} 학생의 "${r.itemName}" ${r.quantity}개를 반납 처리할까요?',
      confirmText: '반납 처리',
    );
    if (!ok || !context.mounted) return;

    final done = rentalStore.processReturn(r);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '반납 처리했습니다.' : '처리할 수 없는 상태입니다.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final out = rentalStore.rentals.where((r) => r.isOut).toList()
      ..sort((a, b) => a.returnDate.compareTo(b.returnDate));
    final upcoming = rentalStore.rentals
        .where((r) => r.status == RentalStatus.reserved)
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    if (out.isEmpty && upcoming.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.assignment_turned_in_outlined,
                size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('반납을 기다리는 물품이 없습니다.'),
          ],
        ),
      );
    }

    final today = dateOnly(DateTime.now());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '대여 중 ${out.length}건 (반납 예정일이 빠른 순)',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (out.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('현재 대여 중인 물품이 없습니다.'),
          ),
        for (final r in out)
          Card(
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
                  Text('대여자: ${r.studentId}'),
                  Text('수량: ${r.quantity}개'),
                  Text(
                    '기간: ${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
                  ),
                  if (r.status == RentalStatus.overdue)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '연체 ${today.difference(dateOnly(r.returnDate)).inDays}일',
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _return(context, r),
                      icon: const Icon(Icons.assignment_return),
                      label: const Text('반납 처리'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          '대여 예정 ${upcoming.length}건 (승인 완료, 시작 전)',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (upcoming.isEmpty) const Text('대여 예정인 건이 없습니다.'),
        for (final r in upcoming)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              title: Text(
                '${r.itemName} ${r.quantity}개',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${r.studentId} · ${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
              ),
              trailing: StatusBadge(r.status),
            ),
          ),
      ],
    );
  }
}