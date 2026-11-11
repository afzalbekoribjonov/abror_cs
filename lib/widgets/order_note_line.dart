import 'package:flutter/material.dart';

import '../models/order.dart';
import '../theme/app_colors.dart';

/// Buyurtma izohi - kartada va buyurtma ichida eng yuqorida ko'rinadi.
///
/// Izoh ko'pincha mijoz haqidagi ogohlantirish bo'ladi ("Injiq mijoz,
/// sifatli ish qilinsin"). Ilgari u yopiq ro'yxat ichida turgani uchun
/// ochmagan xodim ko'rmasdan ishlab ketardi - endi o'zi ko'rinib turadi.
///
/// Izoh bir nechta bo'lsa eng so'nggisi chiqadi, qolganlari soni bilan
/// belgilanadi: qatorlar soni cheklangani uchun karta cho'zilib ketmaydi.
class OrderNoteLine extends StatelessWidget {
  const OrderNoteLine({
    super.key,
    required this.order,
    this.maxLines = 2,
    this.onTap,
  });

  final Order order;

  /// Kartada 2 qator, buyurtma ichida ko'proq.
  final int maxLines;

  /// Buyurtma ichida bosilganda izohlar ro'yxatini ochish uchun.
  final VoidCallback? onTap;

  static bool hasNote(Order order) => order.comments.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final comments = order.comments;
    if (comments.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final latest = comments.last;
    final extra = comments.length - 1;

    final content = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.sticky_note_2_rounded,
                size: 15, color: AppColors.warning),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Izoh: ',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(text: latest.text.trim()),
                  if (extra > 0)
                    TextSpan(
                      text: '   +$extra ta',
                      style: TextStyle(
                        color: context.colorTextSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: content,
    );
  }
}
