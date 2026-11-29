import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_item.dart';
import '../theme/colors.dart';
import '../widgets/confirm_dialog.dart';
import 'package:flutter/material.dart' show Icons;

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  Future<void> _openForm(BuildContext context, {RentalItem? item}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ItemFormDialog(item: item),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(item == null ? '물품을 등록했습니다.' : '물품 정보를 수정했습니다.')),
      );
    }
  }

  Future<void> _delete(BuildContext context, RentalItem item) async {
    final hasHistory = rentalStore.hasHistory(item);
    final ok = await showConfirmDialog(
      context,
      title: '물품 삭제',
      message: hasHistory
          ? '"${item.name}" 물품을 삭제할까요?\n이 물품의 지난 대여 이력도 함께 삭제됩니다.'
          : '"${item.name}" 물품을 삭제할까요?',
      confirmText: '삭제',
      danger: true,
    );
    if (!ok || !context.mounted) return;

    final done = rentalStore.removeItem(item);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          done ? '삭제했습니다.' : '진행 중인 신청이 있어 삭제할 수 없습니다. 먼저 처리해 주세요.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = rentalStore.items;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: () => _openForm(context),
              icon: const Icon(Icons.add),
              label: const Text('새 물품 등록'),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final left = rentalStore.currentAvailable(item);

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('전체 ${item.total}개 · 오늘 대여 가능 $left개'),
                      if (item.note.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '특이사항: ${item.note}',
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _openForm(context, item: item),
                            child: const Text('수정'),
                          ),
                          OutlinedButton(
                            onPressed: () => _delete(context, item),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            child: const Text('삭제'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 물품 등록/수정 창 (item이 null이면 새로 등록)
class _ItemFormDialog extends StatefulWidget {
  const _ItemFormDialog({this.item});

  final RentalItem? item;

  @override
  State<_ItemFormDialog> createState() => _ItemFormDialogState();
}

class _ItemFormDialogState extends State<_ItemFormDialog> {
  late final nameCtrl = TextEditingController(text: widget.item?.name ?? '');
  late final descCtrl =
      TextEditingController(text: widget.item?.description ?? '');
  late final totalCtrl =
      TextEditingController(text: '${widget.item?.total ?? 1}');
  late final noteCtrl = TextEditingController(text: widget.item?.note ?? '');

  String? error;

  @override
  void dispose() {
    nameCtrl.dispose();
    descCtrl.dispose();
    totalCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final item = widget.item;

    final nameError = rentalStore.validateItemName(nameCtrl.text, except: item);
    if (nameError != null) {
      setState(() => error = nameError);
      return;
    }
    if (descCtrl.text.trim().isEmpty) {
      setState(() => error = '물품 설명을 입력해 주세요.');
      return;
    }
    final total = int.tryParse(totalCtrl.text.trim());
    final totalError = rentalStore.validateTotal(item, total);
    if (totalError != null) {
      setState(() => error = totalError);
      return;
    }

    if (item == null) {
      rentalStore.addItem(
        RentalItem(
          name: nameCtrl.text.trim(),
          description: descCtrl.text.trim(),
          total: total!,
          note: noteCtrl.text.trim(),
          icon: Icons.inventory_2_outlined,
        ),
      );
    } else {
      rentalStore.updateItem(
        item,
        name: nameCtrl.text,
        description: descCtrl.text,
        total: total!,
        note: noteCtrl.text,
      );
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.item == null;

    return AlertDialog(
      title: Text(isNew ? '새 물품 등록' : '물품 수정'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: '물품 이름'),
            ),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: '물품 설명'),
            ),
            TextField(
              controller: totalCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '전체 보유 수량'),
            ),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: '특이사항 (선택)',
                hintText: '학생에게 상세 화면에서 보여 줍니다.',
              ),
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
          onPressed: () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isNew ? '등록' : '저장'),
        ),
      ],
    );
  }
}