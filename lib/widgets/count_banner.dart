import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Bo'lim ro'yxati tepasidagi hisoblagich ("12 buyurtma").
class CountBanner extends StatelessWidget {
  const CountBanner({super.key, required this.count, this.label = 'buyurtma'});

  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$count',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            TextSpan(text: ' $label'),
          ],
        ),
        style: TextStyle(
          color:
              context.isDarkMode ? AppColors.primaryLight : AppColors.primary,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
      ),
    );
  }
}
