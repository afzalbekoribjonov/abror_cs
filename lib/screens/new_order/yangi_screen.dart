import 'package:flutter/material.dart';

import '../../layout/adaptive_card_list.dart';
import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../utils/date_utils.dart';
import '../../widgets/count_banner.dart';
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/order_card.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/section_menu_action.dart';
import '../../widgets/ui_kit.dart';
import 'new_order_screen.dart';

/// "Yangi" bo'limi - AYNAN BUGUN ochilgan buyurtmalar ro'yxati,
/// eng so'nggisi birinchi.
///
/// Buyurtma yaratish alohida ekranda: o'ng pastdagi "+" tugmasi orqali
/// ochiladi. Shunda bo'limning o'zi kun davomida nima qabul qilinganini
/// ko'rsatib turadi, forma esa faqat kerak bo'lganda ochiladi.
///
/// Ro'yxat qo'shimcha Firebase so'rovi talab qilmaydi: kundalik ish
/// oqimi (`streamWorkdayOrders`) allaqachon yuklangan, bu yerda u
/// shunchaki sana bo'yicha filtrlanadi.
class YangiScreen extends StatelessWidget {
  const YangiScreen({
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

  bool get _canCreate => access.has(WorkSection.yangi);

  Future<void> _create(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final orderId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => NewOrderScreen(
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          access: access,
        ),
      ),
    );
    if (orderId == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text('Buyurtma #$orderId yaratildi')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = todaysOrders(orders);

    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Yangi',
          employeeName: currentUserName,
          access: access,
          icon: Icons.note_add_rounded,
        ),
        actions: [
          OrderSearchAction(
            orders: orders,
            currentUserId: currentUserId,
            currentUserName: currentUserName,
            access: access,
            section: WorkSection.yangi,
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
      floatingActionButton: _canCreate && today.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _create(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Buyurtma'),
            )
          : null,
      body: today.isEmpty
          ? _Empty(
              canCreate: _canCreate,
              onCreate: () => _create(context),
            )
          : AdaptiveCardList(
              padding: EdgeInsets.fromLTRB(
                // Pastdagi "+" tugmasi oxirgi kartani to'sib qolmasligi
                // uchun qo'shimcha joy.
                16, 12, 16, 92 + MediaQuery.of(context).padding.bottom,
              ),
              header: Align(
                alignment: Alignment.centerLeft,
                child: CountBanner(
                  count: today.length,
                  label: 'buyurtma bugun',
                ),
              ),
              itemCount: today.length,
              itemBuilder: (context, index) => OrderCard(
                order: today[index],
                currentUserId: currentUserId,
                currentUserName: currentUserName,
                access: access,
                section: WorkSection.yangi,
              ),
            ),
    );
  }
}

/// Bugun ochilgan buyurtmalar - eng so'nggisi birinchi.
///
/// Bekor qilinganlari chiqmaydi: ular ish jarayonidan chiqqan va
/// mijoz tarixida sababi bilan saqlanadi.
List<Order> todaysOrders(List<Order> orders) {
  final result = orders
      .where((o) => !o.isCancelled && isToday(o.createdAt))
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return result;
}

class _Empty extends StatelessWidget {
  const _Empty({required this.canCreate, required this.onCreate});

  final bool canCreate;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.note_add_outlined,
      title: 'Bugun hali buyurtma ochilmagan',
      action: canCreate
          ? FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Yangi buyurtma'),
            )
          : null,
    );
  }
}
