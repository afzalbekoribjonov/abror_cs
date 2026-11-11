import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/staff_access.dart';
import '../models/work_section.dart';
import '../screens/work/daily_work_screen.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';
import '../utils/wash_stats.dart';

/// Bo'lim ro'yxati tepasidagi "Bugun" tugmasi - bugun shu bosqichdan
/// o'tgan xizmatlar sonini ko'rsatadi va bosilganda kunlik statistika
/// ([DailyWorkScreen]) ochiladi.
///
/// Sanoq allaqachon qurilmada mavjud [orders] ro'yxati ustida
/// hisoblanadi - qo'shimcha Firebase so'rovi ketmaydi.
class DailyWorkButton extends StatelessWidget {
  const DailyWorkButton({
    super.key,
    required this.orders,
    required this.stage,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
  });

  final List<Order> orders;
  final WorkStage stage;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;
  final WorkSection? section;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final count = workLogForRange(
      orders,
      startOfDay(now),
      endOfDay(now),
      stage: stage,
    ).length;
    final accent = stage == WorkStage.yuvildi
        ? AppColors.statusWashing
        : AppColors.statusReadyDelivery;

    return Material(
      color: accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DailyWorkScreen(
              stage: stage,
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
              section: section,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 5, 7, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.today_rounded, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                'Bugun · $count ta',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 16, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
