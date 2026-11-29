import 'package:flutter/material.dart';

import '../data/rental_store.dart';
import '../models/rental_item.dart';

class ItemListPage extends StatefulWidget {
  const ItemListPage({
    super.key,
    required this.items,
    required this.onSelect,
  });

  final List<RentalItem> items;
  final ValueChanged<RentalItem> onSelect;

  @override
  State<ItemListPage> createState() => _ItemListPageState();
}

class _ItemListPageState extends State<ItemListPage> {
  String keyword = '';
  bool onlyAvailable = false;

  @override
  Widget build(BuildContext context) {
    final matched = widget.items.where((item) {
      return item.name.toLowerCase().contains(keyword.toLowerCase());
    }).toList();

    // 대여 가능한 물품을 위로, 품절은 아래로 (원래 순서는 유지)
    final inStock =
        matched.where((i) => rentalStore.currentAvailable(i) > 0).toList();
    final soldOut =
        matched.where((i) => rentalStore.currentAvailable(i) == 0).toList();
    final sorted = onlyAvailable ? inStock : [...inStock, ...soldOut];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: '물품 이름 검색',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => keyword = value),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FilterChip(
              label: const Text('오늘 대여 가능한 물품만'),
              selected: onlyAvailable,
              onSelected: (value) => setState(() => onlyAvailable = value),
            ),
          ),
        ),
        Expanded(
          child: sorted.isEmpty
              ? const Center(child: Text('검색 결과가 없습니다.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: sorted.length,
                  itemBuilder: (context, index) {
                    final item = sorted[index];
                    final left = rentalStore.currentAvailable(item);
                    final available = left > 0;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: available ? null : Colors.grey.shade200,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: CircleAvatar(
                          radius: 26,
                          backgroundColor:
                              available ? null : Colors.grey.shade300,
                          child: Icon(
                            item.icon,
                            size: 28,
                            color: available ? null : Colors.grey,
                          ),
                        ),
                        title: Text(
                          item.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: available ? null : Colors.grey.shade600,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            available
                                ? '오늘 대여 가능 · 남은 수량 $left개 / 전체 ${item.total}개'
                                : '오늘은 품절 · 다른 날짜는 가능할 수 있어요',
                            style: TextStyle(
                              color: available
                                  ? Colors.green.shade700
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => widget.onSelect(item),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}