import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../theme/app_colors.dart';

/// Kategoriya ranglari palitrasi (kategoriyada tartib raqami saqlanadi).
const expenseCategoryPalette = <Color>[
  Color(0xFF2563EB),
  Color(0xFF059669),
  Color(0xFFD97706),
  Color(0xFF7C3AED),
  Color(0xFFDC2626),
  Color(0xFF0284C7),
  Color(0xFFDB2777),
  Color(0xFF65A30D),
  Color(0xFF0D9488),
  Color(0xFFEA580C),
];

Color colorOfCategory(ExpenseCategory c) => c.isOther
    ? AppColors.statusWarehouse
    : expenseCategoryPalette[c.color % expenseCategoryPalette.length];

/// Kategoriyaning bosh harfi yozilgan rangli belgisi.
class CategoryDot extends StatelessWidget {
  const CategoryDot({super.key, required this.category, this.size = 38});

  final ExpenseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = colorOfCategory(category);
    final letter = category.name.trim().isEmpty
        ? '?'
        : category.name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: category.isOther
          ? Icon(Icons.more_horiz_rounded, color: color, size: size * 0.55)
          : Text(
              letter,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.42,
                height: 1,
              ),
            ),
    );
  }
}
