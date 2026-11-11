import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_item.dart';
import '../theme/app_colors.dart';
import '../utils/order_copy.dart';

/// Qaytarish natijasi.
class ReturnRequest {
  const ReturnRequest({
    required this.items,
    required this.reason,
    required this.byPickup,
  });

  /// Qaytariladigan xizmatlar - hammasi bo'lishi shart emas.
  final List<OrderItem> items;
  final String reason;

  /// true - biz borib olib kelamiz, false - mijoz o'zi keltiradi.
  final bool byPickup;
}

/// Mijoz norozi bo'lgan xizmatlarni qaytarib olish oynasi.
///
/// Sabab majburiy: keyinchalik qaysi xizmat turida va qaysi xodimda
/// qayta ish ko'pligini aniqlash uchun shu yozuv kerak.
class ReturnOrderSheet extends StatefulWidget {
  const ReturnOrderSheet({super.key, required this.order});

  final Order order;

  @override
  State<ReturnOrderSheet> createState() => _ReturnOrderSheetState();
}

class _ReturnOrderSheetState extends State<ReturnOrderSheet> {
  /// Tez tanlanadigan sabablar - qo'lda yozish shart emas.
  static const _reasons = [
    'Toza yuvilmagan',
    'Dog\' qolgan',
    'Hid bor',
    'Shikast yetgan',
  ];

  final _reasonCtrl = TextEditingController();
  final _selected = <String>{};
  String? _error;

  /// Faqat mijozga topshirilgan xizmatlar qaytarilishi mumkin.
  List<OrderItem> get _returnable =>
      widget.order.items.where((i) => i.isDelivered).toList();

  bool _byPickup = true;

  @override
  void initState() {
    super.initState();
    // Odatda buyurtmaning hammasi qaytadi - bittasi qaytsa xodim
    // belgisini olib tashlaydi.
    _selected.addAll(_returnable.map((i) => i.key));
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final items = _returnable.where((i) => _selected.contains(i.key)).toList();
    if (items.isEmpty) {
      setState(() => _error = 'Kamida bitta xizmatni belgilang');
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Sababni yozing yoki tayyoridan tanlang');
      return;
    }
    Navigator.of(context).pop(ReturnRequest(
      items: items,
      reason: reason,
      byPickup: _byPickup,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _returnable;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_return_rounded,
                    color: AppColors.danger),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Qaytarib olish',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '${widget.order.code} · ${widget.order.customerName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),

            Text(
              'Qaysi xizmatlar qaytadi',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: context.colorSurfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  for (final item in items)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(item.key),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selected.add(item.key);
                        } else {
                          _selected.remove(item.key);
                        }
                        _error = null;
                      }),
                      title: Text(
                        _label(item),
                        style: theme.textTheme.bodyMedium,
                      ),
                      subtitle: item.itemId.isEmpty
                          ? null
                          : Text(item.itemId, style: theme.textTheme.bodySmall),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            Text(
              'Sabab',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final reason in _reasons)
                  ActionChip(
                    label: Text(reason, style: const TextStyle(fontSize: 12.5)),
                    onPressed: () => setState(() {
                      _reasonCtrl.text = reason;
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reasonCtrl,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: const InputDecoration(
                labelText: 'Sabab (majburiy)',
                hintText: 'Masalan: chekkasida dog\' qolgan',
              ),
            ),

            const SizedBox(height: 16),
            Text(
              'Sexga qanday keladi',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            // Ikonkasiz: tor (360 dp) telefonda ikonka bilan uzun yozuv
            // tugmaga sig'may qolardi.
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('Biz olib kelamiz'),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Mijoz keltiradi'),
                ),
              ],
              selected: {_byPickup},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _byPickup = s.first),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 16, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mijoz qayta to\'lamaydi. Olingan pul ham, buyurtma '
                      'raqami ham o\'z joyida qoladi.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: _submit,
              icon: const Icon(Icons.assignment_return_rounded, size: 18),
              label: Text('${_selected.length} ta xizmatni qaytarish'),
            ),
          ],
        ),
      ),
    );
  }

  String _label(OrderItem item) {
    final size = shortSizeLabel(item.hajm);
    return size.isEmpty ? item.productName : '${item.productName} ($size)';
  }
}
