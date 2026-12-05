import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../utils/date_format.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/due_badge.dart';
import '../widgets/search_sort_bar.dart';
import '../widgets/status_badge.dart';

class AdminReturnsPage extends StatefulWidget {
  const AdminReturnsPage({super.key});

  @override
  State<AdminReturnsPage> createState() => _AdminReturnsPageState();
}

class _AdminReturnsPageState extends State<AdminReturnsPage> {
  String keyword = '';
  int sortIndex = 0;

  static const sortLabels = [
    '반납일 빠른 순 (연체 먼저)',
    '반납일 늦은 순',
    '학번순',
    '물품 이름순',
  ];

  bool _matchesKeyword(RentalRecord r) {
    final kw = keyword.trim();
    if (kw.isEmpty) return true;
    return r.studentId.contains(kw) ||
        rentalStore.nameOf(r.studentId).contains(kw) ||
        r.itemName.contains(kw);
  }

  void _sortRecords(List<RentalRecord> list) {
    switch (sortIndex) {
      case 1:
        list.sort((a, b) => b.returnDate.compareTo(a.returnDate));
      case 2:
        list.sort((a, b) => a.studentId.compareTo(b.studentId));
      case 3:
        list.sort((a, b) => a.itemName.compareTo(b.itemName));
      default:
        list.sort((a, b) => a.returnDate.compareTo(b.returnDate));
    }
  }

  Future<void> _return(RentalRecord r) async {
    final ok = await showConfirmDialog(
      context,
      title: '반납 처리',
      message:
          '${rentalStore.displayName(r.studentId)}님의 "${r.itemName}" ${r.quantity}개를 반납 처리할까요?',
      confirmText: '반납 처리',
    );
    if (!ok || !mounted) return;

    final done = await rentalStore.returnItem(r);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '반납 처리했습니다.' : '처리할 수 없는 상태입니다.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allOut = rentalStore.rentals.where((r) => r.isOut).toList();
    final allUpcoming = rentalStore.rentals
        .where((r) => r.status == RentalStatus.reserved)
        .toList();

    final out = allOut.where(_matchesKeyword).toList();
    final upcoming = allUpcoming.where(_matchesKeyword).toList();
    _sortRecords(out);
    upcoming.sort((a, b) => a.startDate.compareTo(b.startDate));

    final Widget body;
    if (allOut.isEmpty && allUpcoming.isEmpty) {
      body = const Center(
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
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '대여 중 ${out.length}건',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (out.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('해당하는 대여 중인 물품이 없습니다.'),
            ),
          for (final r in out) _outCard(r),
          const SizedBox(height: 12),
          Text(
            '대여 예정 ${upcoming.length}건 (승인 완료, 시작 전)',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (upcoming.isEmpty) const Text('해당하는 대여 예정 건이 없습니다.'),
          for (final r in upcoming) _upcomingCard(r),
        ],
      );
    }

    return Column(
      children: [
        SearchSortBar(
          hint: '이름, 학번, 물품 검색',
          onSearch: (v) => setState(() => keyword = v),
          sortLabels: sortLabels,
          sortIndex: sortIndex,
          onSort: (i) => setState(() => sortIndex = i),
        ),
        Expanded(child: body),
      ],
    );
  }

  Widget _outCard(RentalRecord r) {
    final due = dueInfoFor(r);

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
            if (due != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DueBadge(due),
              ),
            const SizedBox(height: 8),
            Text('대여자: ${rentalStore.displayName(r.studentId)}'),
            Text('수량: ${r.quantity}개'),
            Text(
              '기간: ${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _return(r),
                icon: const Icon(Icons.assignment_return),
                label: const Text('반납 처리'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _upcomingCard(RentalRecord r) {
    final due = dueInfoFor(r);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(
          '${r.itemName} ${r.quantity}개',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${rentalStore.displayName(r.studentId)} · '
          '${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
        ),
        trailing: due == null ? StatusBadge(r.status) : DueBadge(due),
      ),
    );
  }
}