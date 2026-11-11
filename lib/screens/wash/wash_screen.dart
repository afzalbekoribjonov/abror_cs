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

/// Xizmati hali qo'shilmagan (soni/o'lchami keyin kiritiladigan)
/// buyurtmalar ham shu yerda ko'rinadi - aks holda ular hech qayerda
/// ko'rinmay, "yo'qolib" qoladi.
bool _needsWash(Order order) {
  if (!order.status.isInWorkshop) return false;
  if (order.items.isEmpty) return true;
  return order.items.any(
    (i) =>
        !i.isDelivered &&
        (i.status == ItemStatus.yuvilmoqda ||
            i.status == ItemStatus.qaytaYuvildi),
  );
}

/// "Yuvish" bo'limi - sexga kirgan, hali xizmat qo'shilmagan yoki kamida
/// bitta xizmati "Yuvilmoqda"/"Qayta yuvildi" holatida bo'lgan
/// buyurtmalarni ko'rsatadi.
class WashScreen extends StatefulWidget {
  const WashScreen({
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
  State<WashScreen> createState() => _WashScreenState();
}

/// Bir nechta xizmatni belgilab, bir yo'la qadoqlashga o'tkazish mumkin.
class _WashScreenState extends State<WashScreen>
    with BulkSelection<WashScreen> {
  @override
  Widget build(BuildContext context) {
    final orders = widget.orders;
    final access = widget.access;
    final currentUserId = widget.currentUserId;
    final currentUserName = widget.currentUserName;
    final filtered = orders.where(_needsWash).toList();
    final canBulk = access.canActIn(WorkSection.yuvish, WorkSection.yuvish);
    final eligible = filtered
        .where((o) => o.items.any((i) => canBulkToPackaging(o, i)))
        .toList();
    // Belgilash rejimida faqat belgilasa bo'ladigan buyurtmalar qoladi.
    final shown = selecting ? eligible : filtered;
    final selectedCount = bulkSelection(filtered, selected, canBulkToPackaging)
        .fold<int>(0, (s, g) => s + g.items.length);

    final volume = volumeOfItems(filtered.expand((o) => o.items.where((i) =>
        !i.isDelivered &&
        (i.status == ItemStatus.yuvilmoqda ||
            i.status == ItemStatus.qaytaYuvildi))));

    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Yuvish',
          employeeName: currentUserName,
          access: access,
          icon: Icons.local_laundry_service_rounded,
          color: AppColors.statusWashing,
        ),
        actions: [
          if (canBulk && (selecting || eligible.isNotEmpty))
            BulkToggleAction(selecting: selecting, onPressed: toggleSelecting),
          OrderSearchAction(
            orders: orders,
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            access: access,
            section: WorkSection.yuvish,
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
        actionLabel: 'Qadoqlashga',
        actionIcon: Icons.inventory_2_rounded,
        onApply: () => applyBulk(
          orders: filtered,
          eligible: canBulkToPackaging,
          toStatus: ItemStatus.qadoqlashda,
          access: access,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          doneText: (n) => '$n ta xizmat qadoqlashga o\'tkazildi',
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
                      color: AppColors.statusWashing,
                    ),
                  ),
                ],
                const Spacer(),
                DailyWorkButton(
                  orders: orders,
                  stage: WorkStage.yuvildi,
                  currentUserId: currentUserId,
                  currentUserName: currentUserName,
                  access: access,
                  section: WorkSection.yuvish,
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? EmptyState(
                    icon: Icons.local_laundry_service_rounded,
                    title: 'Yuvish navbati bo\'sh',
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
                      section: WorkSection.yuvish,
                      footer: bulkFooter(shown[index], canBulkToPackaging),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

int washBadgeCount(List<Order> orders) => orders.where(_needsWash).length;
