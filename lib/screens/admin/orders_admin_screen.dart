import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/order_card.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/stream_error_view.dart';

/// Boshqaruvchi uchun barcha buyurtmalar tarixi - haqiqiy kalendar bo'yicha
/// kunlik/haftalik/oylik filtr, shu davrdagi buyurtmalar soni va daromad.
class OrdersAdminScreen extends StatefulWidget {
  const OrdersAdminScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
  });

  final String currentUserId;
  final String currentUserName;

  @override
  State<OrdersAdminScreen> createState() => _OrdersAdminScreenState();
}

class _OrdersAdminScreenState extends State<OrdersAdminScreen> {
  PeriodSelection _selection = PeriodSelection.currentMonth();
  final _service = OrderService();

  /// Firebase'dan aynan tanlangan davrda YARATILGAN buyurtmalar so'raladi.
  /// Oqim faqat davr o'zgarganda qayta yaratiladi - build() ichida
  /// chaqirilsa ro'yxat har safar "yuklanmoqda"ga qaytib flicker qilardi.
  late Stream<List<Order>> _ordersStream = _buildStream();

  Stream<List<Order>> _buildStream() =>
      _service.streamCreatedBetween(_selection.start, _selection.end);

  void _onPeriodChanged(PeriodSelection selection) {
    if (selection == _selection) return;
    setState(() {
      _selection = selection;
      _ordersStream = _buildStream();
    });
  }

  void _retry() => setState(() {
        _service.retryAllOrders();
        _ordersStream = _buildStream();
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return StreamBuilder<List<Order>>(
      stream: _ordersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Buyurtmalar')),
            body: StreamErrorView(error: snapshot.error!, onRetry: _retry),
          );
        }
        final allOrders = snapshot.data ?? const <Order>[];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Buyurtmalar'),
            actions: [
              OrderSearchAction(
                orders: allOrders,
                currentUserId: widget.currentUserId,
                currentUserName: widget.currentUserName,
                access: const StaffAccess.admin(),
              ),
            ],
          ),
          body: Builder(
            builder: (context) {
              // So'rov allaqachon tanlangan davr bo'yicha kelgan - bu yerda
              // faqat chegaralarni aniq tekshiramiz (Firebase oralig'i
              // millisekundgacha bir xil bo'lsa ham, ehtiyot uchun).
              final filtered = allOrders
                  .where((o) => isWithinRange(
                      o.createdAt, _selection.start, _selection.end))
                  .toList();
              // Bekor qilingan buyurtma bajarilmagan - daromadga kirmaydi,
              // lekin ro'yxatda sababi bilan ko'rinib turadi.
              final filteredRevenue = filtered
                  .where((o) => !o.isCancelled)
                  .fold<double>(0, (sum, o) => sum + o.totalPrice);

              return ListView(
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
                children: [
                  _MonthSummaryCard(
                    label: _selection.label,
                    count: filtered.length,
                    revenue: filteredRevenue,
                  ),
                  const SizedBox(height: 14),
                  PeriodPickerBar(
                    selection: _selection,
                    onChanged: _onPeriodChanged,
                  ),
                  const SizedBox(height: 18),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'Bu davrda buyurtma yo\'q',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    )
                  else
                    ...filtered.map(
                      (order) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: OrderCard(
                          order: order,
                          currentUserId: widget.currentUserId,
                          currentUserName: widget.currentUserName,
                          access: const StaffAccess.admin(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _MonthSummaryCard extends StatelessWidget {
  const _MonthSummaryCard({
    required this.label,
    required this.count,
    required this.revenue,
  });

  /// Tanlangan davr nomi ("Sentabr 2026" yoki "3-sentabr, chorshanba").
  final String label;
  final int count;
  final double revenue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF14B8A6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count buyurtma',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Daromad',
                style:
                    theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 4),
              Text(
                fmtSom(revenue),
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
