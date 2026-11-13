import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/take_payment_sheet.dart';

final _dateFormat = DateFormat('dd.MM.yyyy');

/// To'liq to'lanmagan buyurtmalar. Dastavchik topshirish paytida farqni
/// "Qarz" deb belgilaganda buyurtma shu ro'yxatga tushadi.
class DebtorsScreen extends StatefulWidget {
  const DebtorsScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<DebtorsScreen> createState() => _DebtorsScreenState();
}

class _DebtorsScreenState extends State<DebtorsScreen> {
  final _service = OrderService();
  // Faqat qarzi bor buyurtmalar so'raladi - butun tarix emas. Kalendar
  // shu tor ro'yxatni qurilmada filtrlaydi, ya'ni davrni almashtirganda
  // yangi so'rov ketmaydi.
  late final _ordersStream = _service.streamOpenDebts();

  PeriodSelection _selection = PeriodSelection.currentMonth();

  bool get _canSeePhone => widget.access.can(StaffPermission.viewPhone);

  Future<void> _settle(Order order) async {
    final result = await showModalBottomSheet<TakePaymentResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TakePaymentSheet(
        order: order,
        allowDiscount: widget.access.can(StaffPermission.discount),
      ),
    );
    if (result == null || !mounted) return;
    await _service.addPayment(
      order: order,
      amount: result.amount,
      method: result.method,
      byEmployeeId: widget.currentUserId,
      byName: widget.access.isAdmin ? 'Admin' : widget.currentUserName,
      forgiveRemainder: result.forgiveRemainder,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Qarzdorlar')),
      body: StreamBuilder<List<Order>>(
        stream: _ordersStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StreamErrorView(error: snapshot.error!);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          // Qarz yetkazilgan sana bo'yicha filtrlanadi - qarz aynan
          // topshirish paytida paydo bo'ladi.
          final debtors = snapshot.data!
              .where((o) =>
                  o.hasDebt &&
                  o.deliveredAt != null &&
                  isWithinRange(
                      o.deliveredAt!, _selection.start, _selection.end))
              .toList()
            ..sort((a, b) => b.debtAmount.compareTo(a.debtAmount));
          final total = debtors.fold<double>(0, (sum, o) => sum + o.debtAmount);
          // Tanlangan davrdan tashqarida ham yopilmagan qarz bo\'lishi
          // mumkin - u ko\'rinmay qolsa, pul "yo\'qolgandek" tuyuladi.
          final allDebtors = snapshot.data!.where((o) => o.hasDebt).toList();
          final allTotal =
              allDebtors.fold<double>(0, (sum, o) => sum + o.debtAmount);

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              // Kalendar pastroqda turadi - tepada tanlangan davrning
              // umumiy qarzdorligi doim ko'rinib turadi.
              _DebtTotalBanner(
                count: debtors.length,
                total: total,
                selection: _selection,
                allCount: allDebtors.length,
                allTotal: allTotal,
              ),
              const SizedBox(height: 14),
              PeriodPickerBar(
                selection: _selection,
                onChanged: (selection) =>
                    setState(() => _selection = selection),
              ),
              const SizedBox(height: 18),
              if (debtors.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Column(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded,
                            size: 40, color: AppColors.success),
                        const SizedBox(height: 10),
                        Text(
                          'Bu davrda qarzdorlik yo\'q',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...debtors.map(
                  (order) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _DebtorCard(
                      order: order,
                      maskPhone: !_canSeePhone,
                      onSettle: () => _settle(order),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DebtTotalBanner extends StatelessWidget {
  const _DebtTotalBanner({
    required this.count,
    required this.total,
    required this.selection,
    required this.allCount,
    required this.allTotal,
  });

  final int count;
  final double total;
  final PeriodSelection selection;

  /// Barcha davrlar bo\'yicha yopilmagan qarz - tanlangan davrdagidan
  /// farq qilsa qo\'shimcha qator sifatida ko\'rsatiladi.
  final int allCount;
  final double allTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.danger, AppColors.danger.withValues(alpha: 0.72)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.account_balance_wallet_rounded,
              color: Colors.white, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Umumiy qarzdorlik · ${selection.label}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 2),
                Text(
                  fmtSom(total),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '$count ta buyurtma',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
                if (allCount > count) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Barcha davrlar bo\'yicha: ${fmtSom(allTotal)} '
                    '($allCount ta)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DebtorCard extends StatelessWidget {
  const _DebtorCard({
    required this.order,
    required this.maskPhone,
    required this.onSettle,
  });

  final Order order;
  final bool maskPhone;
  final VoidCallback onSettle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    order.code,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    order.customerName,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            PhoneLink(phone: order.customerPhone, masked: maskPhone),
            if (order.address.isNotEmpty) ...[
              const SizedBox(height: 3),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 15, color: context.colorTextSecondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(order.address,
                        style: theme.textTheme.bodySmall, maxLines: 2),
                  ),
                ],
              ),
            ],
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Qarz summasi', style: theme.textTheme.bodySmall),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          fmtSom(order.debtAmount),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onSettle,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.payments_rounded, size: 17),
                  label: const Text('To\'lov'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Buyurtma narxi ${fmtSom(order.totalPrice)} · olingan '
              '${fmtSom(order.totalReceived)}'
              '${order.deliveredAt != null ? ' · ${_dateFormat.format(DateTime.fromMillisecondsSinceEpoch(order.deliveredAt!))}' : ''}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
