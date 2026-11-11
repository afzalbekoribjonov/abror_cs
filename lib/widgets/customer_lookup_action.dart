import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_status.dart';
import '../models/staff_access.dart';
import '../screens/orders/order_detail_screen.dart';
import '../services/order_service.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';
import '../utils/customer_history.dart';
import '../utils/number_format.dart';
import '../utils/phone.dart';

/// Telefon raqami to'liq kiritilganda paydo bo'ladigan belgi.
///
/// Shu raqamga tegishli buyurtma topilsa - tugma ko'rinadi va bosilganda
/// mijozning qisqa tarixi ochiladi. Ma'lumot bo'lmasa hech narsa
/// chizilmaydi, ya'ni yangi mijozda ekran o'zgarmaydi.
///
/// Qidiruv `customerPhone` indeksi bo'yicha aniq so'rov - butun baza
/// yuklanmaydi.
class CustomerLookupAction extends StatefulWidget {
  const CustomerLookupAction({
    super.key,
    required this.phoneListenable,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  /// Telefon maydonining kontrolleri - raqam o'zgarishi kuzatiladi.
  final ValueListenable<TextEditingValue> phoneListenable;

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<CustomerLookupAction> createState() => _CustomerLookupActionState();
}

class _CustomerLookupActionState extends State<CustomerLookupAction> {
  final _service = OrderService();

  StreamSubscription<List<Order>>? _sub;
  String? _watchedPhone;
  List<Order> _orders = const [];

  @override
  void initState() {
    super.initState();
    widget.phoneListenable.addListener(_onPhoneChanged);
    _onPhoneChanged();
  }

  @override
  void dispose() {
    widget.phoneListenable.removeListener(_onPhoneChanged);
    _sub?.cancel();
    super.dispose();
  }

  void _onPhoneChanged() {
    final text = widget.phoneListenable.value.text;
    final phone = isCompletePhone(text) ? normalizePhone(text) : null;
    if (phone == _watchedPhone) return;

    _watchedPhone = phone;
    _sub?.cancel();
    _sub = null;
    if (mounted) setState(() => _orders = const []);

    if (phone == null) return;
    _sub = _service.streamOrdersByPhone(phone).listen(
      (orders) {
        if (!mounted) return;
        setState(() => _orders = orders);
      },
      // Topilmasa tugma shunchaki chiqmaydi - buyurtma yaratishga
      // xalaqit bermaydi.
      onError: (Object _) {},
    );
  }

  void _open() {
    final phone = _watchedPhone;
    if (phone == null || _orders.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerSheet(
        history: customerHistoryFor(_orders, phone),
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        access: widget.access,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_orders.isEmpty) return const SizedBox.shrink();
    final hasDebt = _orders.any((o) => o.hasDebt);
    return IconButton(
      tooltip: 'Mijoz tarixi',
      onPressed: _open,
      icon: Badge(
        label: Text('${_orders.length}'),
        backgroundColor: hasDebt ? AppColors.danger : AppColors.accent,
        child: const Icon(Icons.history_rounded),
      ),
    );
  }
}

/// Mijozning qisqa tarixi: statistika + buyurtmalar ro'yxati.
class _CustomerSheet extends StatefulWidget {
  const _CustomerSheet({
    required this.history,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final CustomerHistory history;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<_CustomerSheet> createState() => _CustomerSheetState();
}

enum _Tab { active, finished }

class _CustomerSheetState extends State<_CustomerSheet> {
  _Tab _tab = _Tab.active;

  static bool _isActive(Order order) =>
      order.status != OrderStatus.yetgazildi && !order.isCancelled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = widget.history;
    final active = history.orders.where(_isActive).toList();
    final finished = history.orders.where((o) => !_isActive(o)).toList();
    final visible = _tab == _Tab.active ? active : finished;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: context.colorBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              history.name.isEmpty ? 'Mijoz' : history.name,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              formatPhoneForDisplay(history.phone),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            _Stats(history: history),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _TabChip(
                    label: 'Faol',
                    count: active.length,
                    selected: _tab == _Tab.active,
                    onTap: () => setState(() => _tab = _Tab.active),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TabChip(
                    label: 'Yakunlangan',
                    count: finished.length,
                    selected: _tab == _Tab.finished,
                    onTap: () => setState(() => _tab = _Tab.finished),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        _tab == _Tab.active
                            ? 'Faol buyurtma yo\'q'
                            : 'Yakunlangan buyurtma yo\'q',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) => _OrderRow(
                        order: visible[index],
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OrderDetailScreen(
                              orderId: visible[index].id,
                              currentUserId: widget.currentUserId,
                              currentUserName: widget.currentUserName,
                              access: widget.access,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.history});

  final CustomerHistory history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _row(theme, 'Buyurtmalar', '${history.orderCount} ta'),
          _row(theme, 'Jami narx', fmtSom(history.totalPrice)),
          _row(theme, 'To\'langan', fmtSom(history.totalPaid),
              color: AppColors.success),
          if (history.totalDebt > 0)
            _row(theme, 'Qarzdorlik', fmtSom(history.totalDebt),
                color: AppColors.danger, bold: true),
          if (history.totalDiscount > 0)
            _row(theme, 'Berilgan chegirma', fmtSom(history.totalDiscount),
                color: AppColors.warning),
          if (history.cancelledCount > 0)
            _row(theme, 'Bekor qilingan', '${history.cancelledCount} ta'),
        ],
      ),
    );
  }

  Widget _row(ThemeData theme, String label, String value,
      {Color? color, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: LabelValueRow(
        label: label,
        value: value,
        labelStyle: theme.textTheme.bodySmall,
        valueStyle: theme.textTheme.bodySmall?.copyWith(
          fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.12)
          : context.colorSurfaceMuted,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(
            '$label · $count',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: selected ? AppColors.primary : context.colorTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ixcham qator: ID, summa va sana. Ro'yxat uzun bo'lsa ham joy
/// egallamasligi uchun bir qatorda turadi.
class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});

  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateTime.fromMillisecondsSinceEpoch(order.createdAt);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            SizedBox(
              width: 54,
              child: Text(
                order.code,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            Expanded(
              child: Text(
                fmtSom(order.totalPrice),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (order.hasDebt)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  'qarz',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Text(
              '${date.day.toString().padLeft(2, '0')}.'
              '${date.month.toString().padLeft(2, '0')}.${date.year}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
