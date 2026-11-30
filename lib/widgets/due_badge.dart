import 'package:flutter/material.dart';

import '../models/rental_record.dart';
import '../theme/colors.dart';
import '../utils/date_format.dart';

/// 반납(또는 대여 시작)까지 남은 기간 표시 정보
class DueInfo {
  const DueInfo(this.label, this.color, this.level, this.icon);

  final String label;
  final Color color;

  /// 0: 대여 시작 전, 1: 여유, 2: 임박(D-3~D-2), 3: 오늘/내일 반납, 4: 연체
  final int level;
  final IconData icon;
}

/// 대여중/연체/예약 확정 건의 반납 일정 정보 (해당 없으면 null)
DueInfo? dueInfoFor(RentalRecord r) {
  final today = dateOnly(DateTime.now());

  switch (r.status) {
    case RentalStatus.reserved:
      final d = dateOnly(r.startDate).difference(today).inDays;
      return DueInfo(
        '대여 시작 D-$d',
        AppColors.primary,
        0,
        Icons.event_available,
      );
    case RentalStatus.renting:
      final d = dateOnly(r.returnDate).difference(today).inDays;
      if (d <= 0) {
        return const DueInfo('오늘 반납', AppColors.danger, 3, Icons.alarm);
      }
      if (d == 1) {
        return const DueInfo('내일 반납 (D-1)', AppColors.danger, 3, Icons.alarm);
      }
      if (d <= 3) {
        return DueInfo('반납 D-$d', AppColors.warning, 2, Icons.schedule);
      }
      return DueInfo('반납 D-$d', AppColors.success, 1, Icons.schedule);
    case RentalStatus.overdue:
      final d = today.difference(dateOnly(r.returnDate)).inDays;
      return DueInfo(
        '연체 $d일',
        AppColors.dangerDark,
        4,
        Icons.warning_amber_rounded,
      );
    case RentalStatus.pending:
    case RentalStatus.returned:
    case RentalStatus.rejected:
    case RentalStatus.cancelled:
      return null;
  }
}

/// 임박/연체 카드를 테두리로 강조하기 위한 모양 (강조할 필요 없으면 null)
ShapeBorder? dueCardShape(DueInfo? due) {
  if (due == null || due.level < 2) return null;
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: BorderSide(color: due.color, width: 1.5),
  );
}

class DueBadge extends StatelessWidget {
  const DueBadge(this.due, {super.key});

  final DueInfo due;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: due.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(due.icon, size: 16, color: due.color),
          const SizedBox(width: 4),
          Text(
            due.label,
            style: TextStyle(
              color: due.color,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
