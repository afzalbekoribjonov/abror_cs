import 'package:flutter/material.dart';

import '../models/order_status.dart';
import '../theme/app_colors.dart';

Color statusColor(OrderStatus status) {
  switch (status) {
    case OrderStatus.olibKelish:
      return AppColors.statusPickup;
    case OrderStatus.ishniBoshlash:
      return AppColors.statusReady;
    case OrderStatus.yuvishda:
      return AppColors.statusWashing;
    case OrderStatus.yetgazishgaTayyor:
      return AppColors.statusReadyDelivery;
    case OrderStatus.yetgazildi:
      return AppColors.statusDelivered;
    case OrderStatus.omborxona:
      return AppColors.statusWarehouse;
    case OrderStatus.bekorQilindi:
      return AppColors.danger;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.compact = false});

  final OrderStatus status;

  /// Ro'yxat kartasi uchun ixcham ko'rinish - qisqa nom va kichik
  /// o'lcham (qarang: [OrderStatus.shortLabel]).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 5 : 6,
            height: compact ? 5 : 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: compact ? 5 : 6),
          Text(
            compact ? status.shortLabel : status.label,
            maxLines: 1,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 11 : 12,
            ),
          ),
        ],
      ),
    );
  }
}
