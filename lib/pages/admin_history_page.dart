import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/due_badge.dart';
import '../widgets/status_badge.dart';

class AdminHistoryPage extends StatefulWidget {
  const AdminHistoryPage({super.key});

  @override
  State<AdminHistoryPage> createState() => _AdminHistoryPageState();
}

class _AdminHistoryPageState extends State<AdminHistoryPage> {
  int filterIndex = 0;
  String keyword = '';

  static const filterLabels = ['전체', '승인 대기', '진행중', '반납완료', '반려·취소'];

  bool _matches(int index, RentalStatus s) {
    switch (index) {
      case 1:
        return s == RentalStatus.pending;
      case 2:
        return s == RentalStatus.reserved ||
            s == RentalStatus.renting ||
            s == RentalStatus.overdue;
      case 3:
        return s == RentalStatus.returned;
      case 4:
        return s == RentalStatus.rejected || s == RentalStatus.cancelled;
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rentalStore,
      builder: (context, _) {
        final all = rentalStore.rentals.reversed.toList();
        final counts = List.generate(
          filterLabels.length,
          (i) => all.where((r) => _matches(i, r.status)).length,
        );
        final kw = keyword.trim();
        final filtered = all.where((r) {
          final okStatus = _matches(filterIndex, r.status);
          final okKeyword = kw.isEmpty ||
              r.studentId.contains(kw) ||
              rentalStore.nameOf(r.studentId).contains(kw) ||
              r.itemName.contains(kw);
          return okStatus && okKeyword;
        }).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('전체 이력')),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: '이름, 학번, 물품 이름 검색',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => keyword = v),
                ),
              ),
              SizedBox(
                height: 56,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  itemCount: filterLabels.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 8),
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
                    ? const Center(child: Text('해당하는 기록이 없습니다.'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final r = filtered[index];
                          final due = dueInfoFor(r);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: dueCardShape(due),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${r.itemName} ${r.quantity}개',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      StatusBadge(r.status),
                                    ],
                                  ),
                                  if (due != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: DueBadge(due),
                                    ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '신청자: ${rentalStore.displayName(r.studentId)}',
                                  ),
                                  Text(
                                    '기간: ${formatDate(r.startDate)} ~ ${formatDate(r.returnDate)}',
                                  ),
                                  Text('신청: ${formatDateTime(r.requestedAt)}'),
                                  if (r.returnedAt != null)
                                    Text('반납: ${formatDateTime(r.returnedAt!)}'),
                                  if (r.status == RentalStatus.rejected)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        '반려 사유: ${r.rejectReason}',
                                        style: const TextStyle(
                                          color: AppColors.danger,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}