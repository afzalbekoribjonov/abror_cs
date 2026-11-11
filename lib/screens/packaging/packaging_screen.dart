import 'package:flutter/material.dart';

import '../../layout/adaptive_card_list.dart';
import '../../models/item_status.dart';
import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../utils/bulk_items.dart';
import '../../utils/wash_stats.dart';
import '../../theme/app_colors.dart';
import '../../utils/dashboard_stats.dart';
import '../../widgets/bulk_selection.dart';
import '../../widgets/count_banner.dart';
import '../../widgets/daily_work_button.dart';
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/order_card.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/section_menu_action.dart';
import '../../widgets/ui_kit.dart';

bool _needsPackaging(Order order) => order.items
    .any((i) => !i.isDelivered && i.status == ItemStatus.qadoqlashda);

/// "Qadoqlash" bo'limi - kamida bitta xizmati "Qadoqlashda" holatida
/// bo'lgan buyurtmalarni ko'rsatadi.
class PackagingScreen extends StatefulWidget {
  const PackagingScreen({
    super.key,
    required this.orders,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final List<Order> orders;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<PackagingScreen> createState() => _PackagingScreenState();
}

/// Bir nechta xizmatni belgilab, bir yo'la "Qadoqlandi" qilish mumkin.
class _PackagingScreenState extends State<PackagingScreen>
    with BulkSelection<PackagingScreen> {
  @override
  Widget build(BuildContext context) {
    final orders = widget.orders;
    final access = widget.access;
    final currentUserId = widget.currentUserId;
    final currentUserName = widget.currentUserName;
    final filtered = orders.where(_needsPackaging).toList();
    final canBulk =
        access.canActIn(WorkSection.qadoqlash, WorkSection.qadoqlash);
    final eligible = filtered
        .where((o) => o.items.any((i) => canBulkToReady(o, i)))
        .toList();
    // Belgilash rejimida faqat belgilasa bo'ladigan buyurtmalar qoladi.
    final shown = selecting ? eligible : filtered;
    final selectedCount = bulkSelection(filtered, selected, canBulkToReady)
        .fold<int>(0, (s, g) => s + g.items.length);

    final volume = volumeOfItems(filtered.expand((o) => o.items
        .where((i) => !i.isDelivered && i.status == ItemStatus.qadoqlashda)));

    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Qadoqlash',
          employeeName: currentUserName,
          access: access,
          icon: Icons.inventory_2_rounded,
          color: AppColors.statusReadyDelivery,
        ),
        actions: [
          if (canBulk && (selecting || eligible.isNotEmpty))
            BulkToggleAction(selecting: selecting, onPressed: toggleSelecting),
          OrderSearchAction(
            orders: orders,
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            access: access,
            section: WorkSection.qadoqlash,
          ),
          AdminPanelAction(
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            access: access,
          ),
          SectionMenuAction(
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            access: access,
          ),
        ],
      ),
      bottomNavigationBar: bulkBar(
        count: selectedCount,
        actionLabel: 'Qadoqlandi',
        actionIcon: Icons.check_circle_rounded,
        onApply: () => applyBulk(
          orders: filtered,
          eligible: canBulkToReady,
          toStatus: ItemStatus.tayyor,
          access: access,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          doneText: (n) => '$n ta xizmat qadoqlandi',
        ),
      ),
      body: Column(
        children: [
          // Ro'yxat tepasidagi qator: chapda navbatdagi buyurtmalar soni,
          // o'ngda esa bugun bajarilgan ish statistikasiga o'tish.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
            child: Row(
              children: [
                CountBanner(count: filtered.length),
                if (volume.label.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Pill(
                      label: volume.label,
                      color: AppColors.statusReadyDelivery,
                    ),
                  ),
                ],
                const Spacer(),
                DailyWorkButton(
                  orders: orders,
                  stage: WorkStage.qadoqlandi,
                  currentUserId: currentUserId,
                  currentUserName: currentUserName,
                  access: access,
                  section: WorkSection.qadoqlash,
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? EmptyState(
                    icon: Icons.inventory_2_rounded,
                    title: 'Qadoqlash navbati bo\'sh',
                  )
                : AdaptiveCardList(
                    padding: EdgeInsets.fromLTRB(
                        16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
                    itemCount: shown.length,
                    itemBuilder: (context, index) => OrderCard(
                      order: shown[index],
                      currentUserId: currentUserId,
                      currentUserName: currentUserName,
                      access: access,
                      section: WorkSection.qadoqlash,
                      footer: bulkFooter(shown[index], canBulkToReady),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

int packagingBadgeCount(List<Order> orders) =>
    orders.where(_needsPackaging).length;
