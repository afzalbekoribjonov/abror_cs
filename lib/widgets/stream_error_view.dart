import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Ma'lumot yuklanmay qolganda ro'yxat jimgina "bo'sh" ko'rinib
/// qolmasligi uchun ishlatiladi - aks holda foydalanuvchi ma'lumot
/// "yo'qolgan" deb o'ylaydi.
///
/// Xatoning texnik matni ekranda ko'rinmaydi: u "Batafsil" ostida
/// yashiringan va faqat kerak bo'lganda ochiladi.
class StreamErrorView extends StatefulWidget {
  const StreamErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  State<StreamErrorView> createState() => _StreamErrorViewState();
}

class _StreamErrorViewState extends State<StreamErrorView> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppColors.danger, size: 36),
            const SizedBox(height: 12),
            Text(
              'Ma\'lumotlarni yuklab bo\'lmadi',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Internet aloqasini tekshirib, qayta urinib ko\'ring.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            if (widget.onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: widget.onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Qayta urinish'),
              ),
            ],
            const SizedBox(height: 6),
            ErrorDetails(
              error: widget.error,
              expanded: _showDetails,
              onToggle: () => setState(() => _showDetails = !_showDetails),
            ),
          ],
        ),
      ),
    );
  }
}

/// Xatoning texnik matni - odatda yopiq turadi. Nosozlik chuqurroq
/// tekshirilishi kerak bo'lganda ochib, nusxalab olish mumkin.
class ErrorDetails extends StatelessWidget {
  const ErrorDetails({
    super.key,
    required this.error,
    required this.expanded,
    required this.onToggle,
  });

  final Object error;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        TextButton(
          onPressed: onToggle,
          child: Text(
            expanded ? 'Yopish' : 'Batafsil',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: context.colorTextSecondary),
          ),
        ),
        if (expanded)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.colorSurfaceMuted,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              error.toString(),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
