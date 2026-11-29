import 'package:flutter/material.dart';

import '../data/rental_policy.dart';
import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';

class MyPage extends StatelessWidget {
  const MyPage({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context) {
    final mine = rentalStore.rentals.where((r) => r.studentId == userId);
    int count(bool Function(RentalRecord) test) => mine.where(test).length;

    final pending = count((r) => r.status == RentalStatus.pending);
    final reserved = count((r) => r.status == RentalStatus.reserved);
    final renting = count((r) => r.status == RentalStatus.renting);
    final overdue = count((r) => r.status == RentalStatus.overdue);
    final returned = count((r) => r.status == RentalStatus.returned);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(Icons.person, size: 32, color: AppColors.primary),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '학번 $userId',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '학생 계정',
                      style: TextStyle(color: Colors.black54),
                    ),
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
                  color: overdue > 0 ? AppColors.danger : null,
                ),
                _Row(label: '반납 완료', value: returned),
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
                  '대여 규칙',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text('· 최대 ${RentalPolicy.maxDays}일까지 대여할 수 있습니다.'),
                Text('· 오늘부터 ${RentalPolicy.maxAdvanceDays}일 뒤까지 예약할 수 있습니다.'),
                Text('· 동시에 최대 ${RentalPolicy.maxActivePerStudent}건까지 진행할 수 있습니다.'),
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