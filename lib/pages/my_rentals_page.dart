import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/due_badge.dart';
import '../widgets/status_badge.dart';

class MyRentalsPage extends StatefulWidget {
  const MyRentalsPage({super.key, required this.studentId});

  final String studentId;

  @override
  State<MyRentalsPage> createState() => _MyRentalsPageState();
}

class _MyRentalsPageState extends State<MyRentalsPage> {
  int filterIndex = 0;

  static const filterLabels = ['전체', '승인 대기', '진행중', '종료'];

  bool _matches(int index, RentalStatus s) {
    switch (index) {
      case 1:
        return s == RentalStatus.pending;
      case 2:
        return s == RentalStatus.reserved ||
            s == RentalStatus.renting ||
            s == RentalStatus.overdue;
      case 3:
        return s == RentalStatus.returned ||
            s == RentalStatus.rejected ||
            s == RentalStatus.cancelled;
      default:
        return true;
    }
  }

  String _description(RentalStatus status) {
    switch (status) {
      case RentalStatus.pending:
        return '관리자 승인을 기다리고 있습니다.';
      case RentalStatus.reserved:
        return '승인되었습니다. 대여 시작일에 물품을 수령하세요.';
      case RentalStatus.renting:
        return '대여 중입니다. 반납 예정일까지 반납해 주세요.';
      case RentalStatus.overdue:
        return '반납 예정일이 지났습니다. 바로 반납해 주세요.';
      case RentalStatus.returned:
        return '반납이 완료되었습니다.';
      case RentalStatus.rejected:
        return '신청이 반려되었습니다.';
      case RentalStatus.cancelled:
        return '신청이 취소되었습니다.';
    }
  }

  Future<void> _cancel(RentalRecord rental) async {
    final reserved = rental.stage == RentalStage.approved;
    final ok = await showConfirmDialog(
      context,
      title: reserved ? '예약 취소' : '신청 취소',
      message: '"${rental.itemName}" ${rental.quantity}개를 취소할까요?',
      confirmText: '취소하기',
      cancelText: '닫기',
      danger: true,
    );
    if (!ok || !mounted) return;

    final done = await rentalStore.cancel(rental);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(done ? '취소되었습니다.' : '이미 처리되어 취소할 수 없습니다.'),
      ),
    );
  }

  Widget _buildCard(RentalRecord rental) {
    final status = rental.status;
    final color = statusColor(status);
    final due = dueInfoFor(rental);
    final today = dateOnly(DateTime.now());
    final daysLeft = dateOnly(rental.returnDate).difference(today).inDays;

    final showReminder = status == RentalStatus.reserved ||
        status == RentalStatus.renting ||
        status == RentalStatus.overdue;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: dueCardShape(due),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    rental.itemName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                StatusBadge(status),
              ],
            ),
            if (due != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DueBadge(due),
              ),
            const SizedBox(height: 8),
            Text('수량: ${rental.quantity}개'),
            Text('대여 시작일: ${formatDate(rental.startDate)}'),
            Text('반납 예정일: ${formatDate(rental.returnDate)}'),
            Text('대여 기간: ${rental.days}일'),
            Text('신청일: ${formatDate(rental.requestedAt)}'),
            const SizedBox(height: 10),
            Text(
              _description(status),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            if (status == RentalStatus.rejected)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '반려 사유: ${rental.rejectReason}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            if (rental.canCancel) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _cancel(rental),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                icon: const Icon(Icons.cancel_outlined),
                label: Text(
                  rental.stage == RentalStage.approved ? '예약 취소' : '신청 취소',
                ),
              ),
            ],
            if (showReminder) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  final message = daysLeft < 0
                      ? '반납 예정일이 지났습니다.'
                      : daysLeft == 0
                          ? '알림 시뮬레이션: 오늘은 반납 예정일입니다!'
                          : daysLeft == 1
                              ? '알림 시뮬레이션: 내일 반납 예정입니다!'
                              : '알림 시뮬레이션: 반납까지 $daysLeft일 남았습니다.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(message)),
                  );
                },
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('반납 알림 테스트'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = rentalStore.rentals
        .where((r) => r.studentId == widget.studentId)
        .toList()
        .reversed
        .toList();

    if (mine.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.assignment_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('아직 예약한 물품이 없습니다.'),
            SizedBox(height: 4),
            Text('물품 목록에서 원하는 물품을 예약해 보세요.'),
          ],
        ),
      );
    }

    final counts = List.generate(
      filterLabels.length,
      (i) => mine.where((r) => _matches(i, r.status)).length,
    );
    final filtered =
        mine.where((r) => _matches(filterIndex, r.status)).toList();

    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            itemCount: filterLabels.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              return ChoiceChip(
                label: Text('${filterLabels[i]} (${counts[i]})'),
                selected: filterIndex == i,
                onSelected: (_) => setState(() => filterIndex = i),
              );
            },
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('해당하는 내역이 없습니다.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => _buildCard(filtered[index]),
                ),
        ),
      ],
    );
  }
}