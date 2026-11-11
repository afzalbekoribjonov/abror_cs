import 'package:flutter/material.dart';

import '../models/item_status.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/staff_access.dart';
import '../services/order_service.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/bulk_items.dart';

/// Bo'lim ekranidagi ommaviy belgilash holati: bir nechta xizmatni
/// tanlab, bir yo'la keyingi bosqichga o'tkazish.
mixin BulkSelection<T extends StatefulWidget> on State<T> {
  bool selecting = false;
  final selected = <String>{};
  bool _applying = false;

  void toggleSelecting() => setState(() {
        selecting = !selecting;
        selected.clear();
      });

  void toggleItem(Order order, OrderItem item) => setState(() {
        final key = bulkKey(order, item);
        if (!selected.remove(key)) selected.add(key);
      });

  /// Buyurtmaning hammasi tanlangan bo'lsa - hammasi olib tashlanadi,
  /// aks holda hammasi tanlanadi.
  void toggleOrder(Order order, List<OrderItem> items) => setState(() {
        final keys = [for (final i in items) bulkKey(order, i)];
        if (keys.every(selected.contains)) {
          selected.removeAll(keys);
        } else {
          selected.addAll(keys);
        }
      });

  /// Karta ostidagi tanlash ro'yxati - faqat belgilash rejimida.
  Widget? bulkFooter(
    Order order,
    bool Function(Order order, OrderItem item) eligible,
  ) {
    if (!selecting) return null;
    final items = [
      for (final i in order.items)
        if (eligible(order, i)) i,
    ];
    if (items.isEmpty) return null;
    return BulkItemsFooter(
      order: order,
      items: items,
      selected: selected,
      onToggle: (item) => toggleItem(order, item),
      onToggleAll: () => toggleOrder(order, items),
    );
  }

  /// Tanlanganlarni [toStatus] ga o'tkazadi va belgilash rejimidan chiqadi.
  Future<void> applyBulk({
    required List<Order> orders,
    required bool Function(Order order, OrderItem item) eligible,
    required ItemStatus toStatus,
    required StaffAccess access,
    required String currentUserId,
    required String currentUserName,
    required String Function(int count) doneText,
  }) async {
    final groups = bulkSelection(orders, selected, eligible);
    final count = groups.fold<int>(0, (s, g) => s + g.items.length);
    if (count == 0 || _applying) return;
    setState(() => _applying = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await OrderService().updateItemsStatus(
        groups: groups,
        toStatus: toStatus,
        byEmployeeId: currentUserId,
        byName: access.isAdmin ? 'Admin' : currentUserName,
      );
      messenger.showSnackBar(SnackBar(content: Text(doneText(count))));
      if (mounted) {
        setState(() {
          selecting = false;
          selected.clear();
        });
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Saqlab bo\'lmadi. Qayta urinib ko\'ring.')));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  /// Ekran pastidagi panel - belgilash rejimida.
  Widget? bulkBar({
    required int count,
    required String actionLabel,
    required IconData actionIcon,
    required VoidCallback onApply,
  }) {
    if (!selecting) return null;
    return BulkActionBar(
      count: count,
      actionLabel: actionLabel,
      actionIcon: actionIcon,
      busy: _applying,
      onClose: toggleSelecting,
      onApply: onApply,
    );
  }
}

/// AppBar'dagi "Belgilash" tugmasi.
class BulkToggleAction extends StatelessWidget {
  const BulkToggleAction({
    super.key,
    required this.selecting,
    required this.onPressed,
  });

  final bool selecting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: selecting ? 'Belgilashni yopish' : 'Bir nechtasini belgilash',
      isSelected: selecting,
      onPressed: onPressed,
      icon: const Icon(Icons.checklist_rounded),
      selectedIcon: const Icon(Icons.close_rounded),
    );
  }
}

/// Karta ostidagi xizmatlar - har birini yoki hammasini tanlash.
class BulkItemsFooter extends StatelessWidget {
  const BulkItemsFooter({
    super.key,
    required this.order,
    required this.items,
    required this.selected,
    required this.onToggle,
    required this.onToggleAll,
  });

  final Order order;
  final List<OrderItem> items;
  final Set<String> selected;
  final ValueChanged<OrderItem> onToggle;
  final VoidCallback onToggleAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked =
        items.where((i) => selected.contains(bulkKey(order, i))).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (items.length > 1)
          _CheckRow(
            value: picked == 0
                ? false
                : picked == items.length
                    ? true
                    : null,
            onTap: onToggleAll,
            child: Text(
              'Hammasi · ${items.length} ta',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        for (final item in items)
          _CheckRow(
            value: selected.contains(bulkKey(order, item)),
            onTap: () => onToggle(item),
            child: Row(
              children: [
                if (item.itemId.isNotEmpty) ...[
                  Text(
                    item.itemId,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.colorTextSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    item.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (item.hajm.isNotEmpty)
                  Text(item.hajm, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.value,
    required this.onTap,
    required this.child,
  });

  /// null - qisman tanlangan.
  final bool? value;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Row(
          children: [
            Checkbox(
              value: value,
              tristate: value == null,
              onChanged: (_) => onTap(),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            const SizedBox(width: 2),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Belgilash rejimidagi pastki panel: soni va amal tugmasi.
class BulkActionBar extends StatelessWidget {
  const BulkActionBar({
    super.key,
    required this.count,
    required this.actionLabel,
    required this.actionIcon,
    required this.busy,
    required this.onClose,
    required this.onApply,
  });

  final int count;
  final String actionLabel;
  final IconData actionIcon;
  final bool busy;
  final VoidCallback onClose;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurface,
        border: Border(top: BorderSide(color: context.colorBorder)),
      ),
      padding: EdgeInsets.fromLTRB(
          8, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Bekor qilish',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
          Expanded(
            child: Text(
              count == 0 ? 'Xizmatlarni tanlang' : '$count ta tanlandi',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 8),
          // Tugma qatorning ko'pi bilan 60 foizini oladi - yozuvi uzun
          // bo'lsa kichrayadi, "N ta tanlandi" siqilib ketmaydi.
          ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.6),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
              onPressed: count == 0 || busy ? null : onApply,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(actionIcon, size: 18),
              label: OneLineLabel(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}
