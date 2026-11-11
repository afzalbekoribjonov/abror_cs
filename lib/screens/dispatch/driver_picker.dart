import 'package:flutter/material.dart';

import '../../models/employee.dart';
import '../../models/order.dart';
import '../../models/work_section.dart';
import '../../theme/app_colors.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/driver_suggestion.dart';
import '../../widgets/ui_kit.dart';

/// Tanlangan dastavchi. [id] bo'sh bo'lsa - biriktirish bekor qilinadi.
class DriverChoice {
  const DriverChoice(this.id, this.name);

  const DriverChoice.none()
      : id = '',
        name = '';

  final String id;
  final String name;

  bool get isNone => id.isEmpty;
}

/// Dastavchilar - Yetgazma bo'limi vakolati bor faol xodimlar.
List<Employee> driversOf(List<Employee> employees) => employees
    .where((e) => e.active && e.sections.contains(WorkSection.yetgazma))
    .toList();

/// Dastavchi tanlash oynasi - har birining hozirgi yuklamasi bilan.
/// Tavsiya qilingani ([suggestion]) eng tepada, qolganlari eng bo'shidan.
Future<DriverChoice?> showDriverPicker(
  BuildContext context, {
  required List<Employee> drivers,
  required List<Order> orders,
  required DriverStage stage,
  required int count,
  String currentDriverId = '',
  DriverSuggestion? suggestion,
}) {
  return showModalBottomSheet<DriverChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _DriverPickerSheet(
      drivers: drivers,
      orders: orders,
      stage: stage,
      count: count,
      currentDriverId: currentDriverId,
      suggestion: suggestion,
    ),
  );
}

class _DriverPickerSheet extends StatelessWidget {
  const _DriverPickerSheet({
    required this.drivers,
    required this.orders,
    required this.stage,
    required this.count,
    required this.currentDriverId,
    required this.suggestion,
  });

  final List<Employee> drivers;
  final List<Order> orders;
  final DriverStage stage;
  final int count;
  final String currentDriverId;
  final DriverSuggestion? suggestion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loads = {for (final d in drivers) d.id: driverLoad(orders, d.id)};
    final suggestedId = suggestion?.driverId;
    final sorted = [...drivers]..sort((a, b) {
        if (a.id == suggestedId) return -1;
        if (b.id == suggestedId) return 1;
        final la = loads[a.id]!;
        final lb = loads[b.id]!;
        final byLoad =
            (la.pickup + la.delivery).compareTo(lb.pickup + lb.delivery);
        return byLoad != 0 ? byLoad : a.fullName.compareTo(b.fullName);
      });

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Dastavchini tanlang', style: theme.textTheme.titleLarge),
              Text(
                '${stage.label} · $count ta buyurtma',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (sorted.isEmpty)
                const DashEmptyNote(
                  text: 'Yetgazma vakolati bor faol xodim yo\'q',
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sorted.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final d = sorted[i];
                      final load = loads[d.id]!;
                      final selected = d.id == currentDriverId;
                      final suggested = d.id == suggestedId;
                      return Material(
                        color: selected
                            ? AppColors.primary.withValues(alpha: 0.10)
                            : context.colorSurfaceMuted,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.of(context)
                              .pop(DriverChoice(d.id, d.fullName)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 11),
                            child: Row(
                              children: [
                                InitialsAvatar(name: d.fullName, size: 40),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              d.fullName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall,
                                            ),
                                          ),
                                          if (suggested) ...[
                                            const SizedBox(width: 6),
                                            const Pill(
                                              label: 'Tavsiya',
                                              color: AppColors.primary,
                                              icon: Icons.auto_awesome_rounded,
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (suggested)
                                        Text(
                                          suggestion!.label,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      Text(
                                        'Olib kelish ${load.pickup} · '
                                        'Yetkazish ${load.delivery}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(Icons.check_circle_rounded,
                                      color: AppColors.primary),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (currentDriverId.isNotEmpty) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pop(const DriverChoice.none()),
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.danger),
                  icon: const Icon(Icons.link_off_rounded, size: 18),
                  label: const Text('Biriktirishni bekor qilish'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Buyurtma kimga biriktirilgani: ism, "Biriktirilmagan" yoki o'zi
/// kelgan mijoz uchun "Mijoz o'zi oladi".
class DriverPill extends StatelessWidget {
  const DriverPill({
    super.key,
    required this.order,
    required this.stage,
    this.withRole = false,
  });

  final Order order;
  final DriverStage stage;

  /// Ism oldidan vazifa ham yoziladi ("Yetkazuvchi: Ali").
  final bool withRole;

  @override
  Widget build(BuildContext context) {
    if (driverIdOf(order, stage).isNotEmpty) {
      final name = driverNameOf(order, stage);
      final shown = name.isEmpty ? 'Biriktirilgan' : name;
      return Pill(
        label: withRole ? '${stage.role}: $shown' : shown,
        color: AppColors.statusDelivered,
        icon: Icons.person_rounded,
      );
    }
    final walkIn = stage == DriverStage.delivery && isWalkIn(order);
    return Pill(
      label: walkIn ? 'Mijoz o\'zi oladi' : 'Biriktirilmagan',
      color: walkIn ? AppColors.statusWarehouse : AppColors.warning,
      icon: walkIn ? Icons.storefront_rounded : Icons.person_off_rounded,
    );
  }
}

/// Oyna ichidagi kichik izoh.
class DashEmptyNote extends StatelessWidget {
  const DashEmptyNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
