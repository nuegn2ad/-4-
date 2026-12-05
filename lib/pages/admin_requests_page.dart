import 'package:flutter/material.dart';

import '../data/reject_reasons.dart';
import '../data/rental_store.dart';
import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/search_sort_bar.dart';
import '../widgets/status_badge.dart';

class AdminRequestsPage extends StatefulWidget {
  const AdminRequestsPage({super.key});

  @override
  State<AdminRequestsPage> createState() => _AdminRequestsPageState();
}

class _AdminRequestsPageState extends State<AdminRequestsPage> {
  String keyword = '';
  int sortIndex = 0;

  static const sortLabels = [
    '오래된 신청 순',
    '최근 신청 순',
    '대여 시작일 빠른 순',
    '물품 이름순',
  ];

  Future<void> _approve(RentalRecord r) async {
    final ok = await showConfirmDialog(
      context,
      title: '예약 승인',
      message:
          '${rentalStore.displayName(r.studentId)}님의 "${r.itemName}" ${r.quantity}개 신청을 승인할까요?',
      confirmText: '승인',
    );
    if (!ok || !mounted) return;

    final done = await rentalStore.approveRequest(r);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '승인했습니다.' : '이미 처리된 신청입니다.')),
    );
  }

  Future<void> _reject(RentalRecord r) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(record: r),
    );
    if (reason == null || !mounted) return;

    final done = await rentalStore.rejectRequest(r, reason);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(done ? '반려했습니다.' : '이미 처리된 신청입니다.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = rentalStore.rentals
        .where((r) => r.stage == RentalStage.pending)
        .toList();

    final kw = keyword.trim();
    final pending = all.where((r) {
      if (kw.isEmpty) return true;
      return r.studentId.contains(kw) ||
          rentalStore.nameOf(r.studentId).contains(kw) ||
          r.itemName.contains(kw);
    }).toList();

    switch (sortIndex) {
      case 1:
        pending.sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      case 2:
        pending.sort((a, b) => a.startDate.compareTo(b.startDate));
      case 3:
        pending.sort((a, b) => a.itemName.compareTo(b.itemName));
      default:
        pending.sort((a, b) => a.requestedAt.compareTo(b.requestedAt));
    }

    final Widget body;
    if (all.isEmpty) {
      body = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('승인을 기다리는 신청이 없습니다.'),
          ],
        ),
      );
    } else if (pending.isEmpty) {
      body = const Center(child: Text('검색 결과가 없습니다.'));
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: pending.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '승인 대기 ${pending.length}건',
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
                  Text('신청자: ${rentalStore.displayName(r.studentId)}'),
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
                          onPressed: () => _reject(r),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          child: const Text('반려'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _approve(r),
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
}

/// 반려 사유를 버튼(칩)으로 고르는 창
class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.record});

  final RentalRecord record;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  /// 선택한 사유 번호. 목록 길이와 같으면 '직접 입력'
  int? selected;
  final controller = TextEditingController();

  bool get isCustom => selected == rejectReasonChoices.length;

  String? get reason {
    final s = selected;
    if (s == null) return null;
    if (isCustom) {
      final t = controller.text.trim();
      return t.isEmpty ? null : t;
    }
    return rejectReasonChoices[s];
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;

    return AlertDialog(
      title: const Text('예약 반려'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${rentalStore.displayName(r.studentId)}님의 '
              '"${r.itemName}" ${r.quantity}개 신청을 반려합니다.\n'
              '반려 사유를 선택해 주세요.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < rejectReasonChoices.length; i++)
                  ChoiceChip(
                    label: Text(rejectReasonChoices[i]),
                    selected: selected == i,
                    onSelected: (_) => setState(() => selected = i),
                  ),
                ChoiceChip(
                  label: const Text('직접 입력'),
                  selected: isCustom,
                  onSelected: (_) => setState(
                    () => selected = rejectReasonChoices.length,
                  ),
                ),
              ],
            ),
            if (isCustom)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: controller,
                  maxLength: 50,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: '반려 사유',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: reason == null ? null : () => Navigator.pop(context, reason),
          child: const Text('반려하기'),
        ),
      ],
    );
  }
}