import 'package:flutter/material.dart';

class RentalItem {
  RentalItem({
    String? id,
    required this.name,
    required this.description,
    required this.total,
    required this.icon,
    this.note = '',
  }) : id = id ?? name;

  /// 물품 고유 번호 (서버 문서 ID). 이름이 바뀌어도 변하지 않습니다.
  final String id;

  String name;
  String description;

  /// 전체 보유 수량 (남은 수량은 기간별로 계산합니다)
  int total;
  IconData icon;

  /// 특이사항 (학생에게 상세 화면에서 보여 줍니다)
  String note;
}