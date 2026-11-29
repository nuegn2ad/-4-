import 'package:flutter/material.dart';

import '../models/rental_record.dart';
import '../theme/colors.dart';

Color statusColor(RentalStatus status) {
  switch (status) {
    case RentalStatus.pending:
      return AppColors.warning;
    case RentalStatus.reserved:
      return AppColors.primary;
    case RentalStatus.renting:
      return AppColors.success;
    case RentalStatus.overdue:
      return AppColors.danger;
    case RentalStatus.returned:
      return AppColors.muted;
    case RentalStatus.rejected:
      return AppColors.purple;
    case RentalStatus.cancelled:
      return AppColors.muted;
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final RentalStatus status;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }
}