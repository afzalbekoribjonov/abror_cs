import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../utils/warehouse.dart';
import '../../widgets/order_card.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/stream_error_view.dart';

/// "Omborxona" - tayyor bo'lib, uzoq vaqt olib ketilmagan buyurtmalar.
///
/// Topshirish sanasidan (yoki tayyor bo'lgan kundan) [warehouseAfterDays]
/// kundan ko'proq o'tgan buyurtma kundalik "Tayyor" ro'yxatidan shu
/// yerga avtomatik o'tadi. Kundalik ro'yxat qisqa qoladi, uzoq turgan
/// yuklar esa bitta joyda ko'rinadi.
///
/// Bu ro'yxat kundalik oqimga kirmaydi - u faqat shu bo'lim ochiq
/// turganda, alohida tor so'rov bilan yuklanadi.
class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  final _service = OrderService();
  late Stream<List<Order>> _stream = _service.streamWarehouseOrders();

  void _retry() => setState(() {
        _service.retryAllOrders();
        _stream = _service.streamWarehouseOrders();
      });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snapshot) {
        final orders = snapshot.data ?? const <Order>[];
        final now = DateTime.now();
        // Eng uzoq kutayotgani birinchi - avval shularni hal qilish kerak.
        final sorted = [...orders]
          ..sort((a, b) => waitingDays(b, now).compareTo(waitingDays(a, now)));

        return Scaffold(
          appBar: AppBar(
            title: const Text('Omborxona'),
            actions: [
              // Faqat omborxonadagi buyurtmalar ichidan qidiradi.
              OrderSearchAction(
                orders: orders,
                currentUserId: widget.currentUserId,
                currentUserName: widget.currentUserName,
                access: widget.access,
                section: WorkSection.yetgazma,
                warehouseOnly: true,
              ),
            ],
          ),
          body: snapshot.hasError
              ? StreamErrorView(error: snapshot.error!, onRetry: _retry)
              : !snapshot.hasData
                  ? const Center(child: CircularProgressIndicator())
                  : _buildList(context, sorted, now),
        );
      },
    );
  }

  Widget _buildList(BuildContext context, List<Order> orders, DateTime now) {
    final unpaid =
        som(orders.fold<double>(0, (sum, o) => sum + o.remainingAmount));

    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, 14, 16, 24 + MediaQuery.of(context).padding.bottom),
      children: [
        _Banner(count: orders.length, unpaid: unpaid),
        const SizedBox(height: 10),
        if (orders.isEmpty)
          const _Empty()
        else
          for (final order in orders)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrderCard(
                order: order,
                currentUserId: widget.currentUserId,
                currentUserName: widget.currentUserName,
                access: widget.access,
                // Topshirish - transport amali, shu sabab buyurtma
                // Yetgazma bo'limi qoidalari bilan ochiladi.
                section: WorkSection.yetgazma,
                accessory: _WaitingChip(days: waitingDays(order, now)),
              ),
            ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.count, required this.unpaid});

  final int count;
  final double unpaid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.statusWarehouse,
            AppColors.statusWarehouse.withValues(alpha: 0.75),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.warehouse_rounded, color: Colors.white, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count ta buyurtma',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  unpaid > 0
                      ? 'Olinmagan pul: ${fmtSom(unpaid)}'
                      : 'Hammasi to\'langan',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "15 kun kutmoqda" - qancha uzoq tursa, shuncha ko'zga tashlanadi.
class _WaitingChip extends StatelessWidget {
  const _WaitingChip({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    // Bir oydan oshgani alohida ajralib turadi.
    final color = days > 30 ? AppColors.danger : AppColors.statusWarehouse;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_bottom_rounded, size: 13, color: color),
            const SizedBox(width: 5),
            Text(
              '$days kun kutmoqda',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Icon(Icons.check_circle_outline_rounded,
              size: 42, color: AppColors.success),
          const SizedBox(height: 12),
          Text(
            'Omborxona bo\'sh',
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            'Uzoq kutib qolgan buyurtma yo\'q',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
