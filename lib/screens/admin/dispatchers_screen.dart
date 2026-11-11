import 'package:flutter/material.dart';

import '../../models/employee.dart';
import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../services/employee_service.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/dispatcher_stats.dart';
import '../../utils/number_format.dart';
import '../../widgets/period_calendar.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/stream_error_view.dart';
import '../activity/delivery_orders_screen.dart';

/// "Dispetcherlar" - buyurtma qabul qiluvchilar statistikasi.
///
/// Ekran BUGUN bilan ochiladi. Kalendardan boshqa kun yoki butun oy
/// tanlanadi. Har bir xodim qatoriga bosilsa, o'sha davrda u ochgan
/// buyurtmalar ro'yxati chiqadi.
///
/// Firebase'dan faqat tanlangan davrda yaratilgan buyurtmalar so'raladi
/// (`createdAt` indeksi bo'yicha) - butun tarix yuklanmaydi.
class DispatchersScreen extends StatefulWidget {
  const DispatchersScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<DispatchersScreen> createState() => _DispatchersScreenState();
}

class _DispatchersScreenState extends State<DispatchersScreen> {
  final _orderService = OrderService();
  late final Stream<List<Employee>> _employees =
      EmployeeService().streamEmployees();

  PeriodSelection _selection = PeriodSelection.today();
  late Stream<List<Order>> _orders = _buildStream();

  Stream<List<Order>> _buildStream() =>
      _orderService.streamCreatedBetween(_selection.start, _selection.end);

  void _onPeriodChanged(PeriodSelection selection) {
    if (selection == _selection) return;
    setState(() {
      _selection = selection;
      _orders = _buildStream();
    });
  }

  void _retry() => setState(() {
        _orderService.retryAllOrders();
        _orders = _buildStream();
      });

  void _open(DispatcherStat stat) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DeliveryOrdersScreen(
          title: '${stat.name} · ${_selection.label}',
          orders: stat.orders,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dispetcherlar')),
      body: StreamBuilder<List<Order>>(
        stream: _orders,
        builder: (context, orderSnap) {
          if (orderSnap.hasError) {
            return StreamErrorView(error: orderSnap.error!, onRetry: _retry);
          }
          return StreamBuilder<List<Employee>>(
            stream: _employees,
            builder: (context, empSnap) {
              final loading = !orderSnap.hasData || !empSnap.hasData;
              final stats = loading
                  ? const <DispatcherStat>[]
                  : dispatcherStats(
                      orders: orderSnap.data!,
                      employees: empSnap.data!,
                      start: _selection.start,
                      end: _selection.end,
                    );
              final total = stats.fold<int>(0, (sum, s) => sum + s.count);

              return ListView(
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
                children: [
                  _Banner(
                    label: _selection.label,
                    total: total,
                    loading: loading,
                  ),
                  const SizedBox(height: 14),
                  PeriodCalendar(
                    value: _selection,
                    onChanged: _onPeriodChanged,
                  ),
                  const SizedBox(height: 16),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (stats.isEmpty)
                    const _Empty()
                  else
                    for (final stat in stats)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _DispatcherCard(
                          stat: stat,
                          onTap: stat.count == 0 ? null : () => _open(stat),
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.label,
    required this.total,
    required this.loading,
  });

  final String label;
  final int total;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.brandGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.support_agent_rounded,
              color: Colors.white, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
                Text(
                  loading ? '...' : '$total ta buyurtma qabul qilindi',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DispatcherCard extends StatelessWidget {
  const _DispatcherCard({required this.stat, required this.onTap});

  final DispatcherStat stat;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = stat.count > 0;
    final initial = stat.name.isEmpty ? '?' : stat.name[0].toUpperCase();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor:
                    (active ? AppColors.primary : context.colorTextSecondary)
                        .withValues(alpha: 0.14),
                child: Text(
                  initial,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color:
                        active ? AppColors.primary : context.colorTextSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stat.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (stat.phone.isNotEmpty)
                      PhoneLink(
                        phone: stat.phone,
                        iconSize: 13,
                        style: theme.textTheme.bodySmall,
                      ),
                    if (active)
                      Text(
                        [
                          fmtSom(stat.totalPrice),
                          if (stat.cancelledCount > 0)
                            '${stat.cancelledCount} tasi bekor qilingan',
                        ].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${stat.count}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: active
                          ? AppColors.primary
                          : context.colorTextSecondary,
                    ),
                  ),
                  Text('buyurtma', style: theme.textTheme.bodySmall),
                ],
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: active ? context.colorTextSecondary : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Text(
        'Buyurtma qabul qila oladigan xodim yo\'q',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}
