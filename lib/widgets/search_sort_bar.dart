import 'package:flutter/material.dart';

/// 검색창 + 정렬 메뉴 (관리자 목록 화면 공통)
class SearchSortBar extends StatelessWidget {
  const SearchSortBar({
    super.key,
    required this.hint,
    required this.onSearch,
    required this.sortLabels,
    required this.sortIndex,
    required this.onSort,
  });

  final String hint;
  final ValueChanged<String> onSearch;
  final List<String> sortLabels;
  final int sortIndex;
  final ValueChanged<int> onSort;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: hint,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: onSearch,
                ),
              ),
              const SizedBox(width: 4),
              PopupMenuButton<int>(
                tooltip: '정렬',
                icon: const Icon(Icons.sort),
                initialValue: sortIndex,
                onSelected: onSort,
                itemBuilder: (context) => [
                  for (var i = 0; i < sortLabels.length; i++)
                    PopupMenuItem<int>(value: i, child: Text(sortLabels[i])),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              '정렬: ${sortLabels[sortIndex]}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}