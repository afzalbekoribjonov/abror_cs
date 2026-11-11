import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/customer_history.dart';
import '../../utils/phone.dart';
import '../../utils/number_format.dart';
import '../../widgets/order_card.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/stream_error_view.dart';

/// "Mijozlar" bo'limi - telefon raqami bo'yicha bitta mijozning butun
/// buyurtmalar tarixi: nechta buyurtma bergan, jami qancha pul, qarzi
/// bormi va qancha chegirma olgan.
///
/// Firebase'dan aynan shu telefon raqamiga tegishli buyurtmalar so'raladi
/// (`customerPhone` indeksi bo'yicha) - butun baza yuklanmaydi, shu sabab
/// mijozlar soni qanchalik ko'p bo'lsa ham natija bir xil tez chiqadi.
class CustomerHistoryScreen extends StatefulWidget {
  const CustomerHistoryScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<CustomerHistoryScreen> createState() => _CustomerHistoryScreenState();
}

class _CustomerHistoryScreenState extends State<CustomerHistoryScreen> {
  final _service = OrderService();

  /// Qidiruv tasdiqlangandan keyin aynan shu raqam bo'yicha oqim
  /// ochiladi - butun buyurtmalar bazasi yuklanmaydi.
  Stream<List<Order>>? _ordersStream;

  final _phoneCtrl = TextEditingController();
  final _phoneFocus = FocusNode();

  /// Tasdiqlangan (qidirish tugmasi bosilgan) raqam. null - hali
  /// qidirilmagan.
  String? _query;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _retry() => setState(() {
        _service.retryAllOrders();
        final phone = _query;
        _ordersStream =
            phone == null ? null : _service.streamOrdersByPhone(phone);
      });

  void _search() {
    final input = _phoneCtrl.text;
    if (!isCompletePhone(input)) {
      setState(() {
        _error = 'Telefon raqamini to\'liq kiriting (9 ta raqam)';
        _query = null;
        _ordersStream = null;
      });
      return;
    }
    _phoneFocus.unfocus();
    final phone = normalizePhone(input);
    setState(() {
      _error = null;
      _query = phone;
      _ordersStream = _service.streamOrdersByPhone(phone);
    });
  }

  void _clear() {
    _phoneCtrl.clear();
    setState(() {
      _query = null;
      _error = null;
      // Oqim yopiladi - yopiq ekran uchun trafik ketmaydi.
      _ordersStream = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mijozlar')),
      body: Column(
        children: [
          _SearchBar(
            controller: _phoneCtrl,
            focusNode: _phoneFocus,
            error: _error,
            hasQuery: _query != null,
            onSearch: _search,
            onClear: _clear,
          ),
          Expanded(
            child: _query == null || _ordersStream == null
                ? const _EmptyState(
                    icon: Icons.person_search_rounded,
                    title: 'Mijozni qidiring',
                    text: 'Telefon raqamini kiriting va "Qidirish" tugmasini '
                        'bosing - shu raqamga tegishli barcha buyurtmalar '
                        'tarixi chiqadi.',
                  )
                : StreamBuilder<List<Order>>(
                    stream: _ordersStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return StreamErrorView(
                            error: snapshot.error!, onRetry: _retry);
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final history =
                          customerHistoryFor(snapshot.data!, _query!);
                      if (history.isEmpty) {
                        return _EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Buyurtma topilmadi',
                          text: '${formatPhoneForDisplay(_query!)} raqamiga '
                              'tegishli buyurtma yo\'q.',
                        );
                      }
                      return _HistoryView(
                        history: history,
                        currentUserId: widget.currentUserId,
                        currentUserName: widget.currentUserName,
                        access: widget.access,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.error,
    required this.hasQuery,
    required this.onSearch,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String? error;
  final bool hasQuery;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: context.colorSurface,
        border: Border(bottom: BorderSide(color: context.colorBorder)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                // Tozalash tugmasi matn kiritilishi bilan darhol paydo
                // bo'lishi kerak - shu sabab kontroller o'zgarishini
                // alohida kuzatamiz.
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => TextField(
                    controller: controller,
                    focusNode: focusNode,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => onSearch(),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Telefon raqami',
                      hintText: '+998 90 123 45 67',
                      prefixIcon: const Icon(Icons.phone_rounded),
                      errorText: error,
                      suffixIcon: value.text.isEmpty && !hasQuery
                          ? null
                          : IconButton(
                              tooltip: 'Tozalash',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: onClear,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                  ),
                  onPressed: onSearch,
                  icon: const Icon(Icons.search_rounded, size: 19),
                  label: const Text('Qidirish'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Topilgan mijozning xulosasi + buyurtmalari.
class _HistoryView extends StatelessWidget {
  const _HistoryView({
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, 20 + MediaQuery.of(context).padding.bottom),
      children: [
        _CustomerBanner(history: history, access: access),
        const SizedBox(height: 14),
        _SummaryRow(
          icon: Icons.receipt_long_rounded,
          color: AppColors.primary,
          label: 'Buyurtmalar narxi jami',
          value: fmtSom(history.totalPrice),
        ),
        const SizedBox(height: 8),
        _SummaryRow(
          icon: Icons.payments_rounded,
          color: AppColors.success,
          label: 'To\'langan',
          value: fmtSom(history.totalPaid),
        ),
        const SizedBox(height: 8),
        _SummaryRow(
          icon: history.hasDebt
              ? Icons.account_balance_wallet_rounded
              : Icons.check_circle_outline_rounded,
          color: history.hasDebt ? AppColors.danger : AppColors.success,
          label: 'Qarzdorlik',
          value: history.hasDebt ? fmtSom(history.totalDebt) : 'Yo\'q',
          emphasise: history.hasDebt,
        ),
        const SizedBox(height: 8),
        _SummaryRow(
          icon: Icons.percent_rounded,
          color: AppColors.warning,
          label: 'Berilgan chegirma',
          value: history.totalDiscount > 0
              ? fmtSom(history.totalDiscount)
              : 'Yo\'q',
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              'Buyurtmalar',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 8),
            Text('${history.orderCount} ta', style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 10),
        ...history.orders.map(
          (order) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OrderCard(
              order: order,
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              access: access,
            ),
          ),
        ),
      ],
    );
  }
}

class _CustomerBanner extends StatelessWidget {
  const _CustomerBanner({required this.history, required this.access});

  final CustomerHistory history;
  final StaffAccess access;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.brandGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Colors.white24,
                child: Text(
                  history.name.isEmpty ? '?' : history.name[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      history.name.isEmpty ? 'Nomsiz mijoz' : history.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      formatPhoneForDisplay(history.phone),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (history.address.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined,
                    size: 15, color: Colors.white70),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    history.address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            history.cancelledCount == 0
                ? 'Bu mijoz ${history.orderCount} marta buyurtma bergan'
                : 'Bu mijoz ${history.orderCount} marta buyurtma bergan · '
                    '${history.cancelledCount} tasi bekor qilingan',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          // Raqamga qo'ng'iroq qilish - vakolat bo'lmasa yashiriladi.
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
              ),
              child: PhoneLink(
                phone: history.phone,
                masked: !access.can(StaffPermission.viewPhone),
                compact: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.emphasise = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool emphasise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: emphasise
            ? color.withValues(alpha: 0.08)
            : context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: emphasise ? color.withValues(alpha: 0.4) : context.colorBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 11),
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: 10),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: emphasise ? color : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: context.colorTextSecondary),
            const SizedBox(height: 14),
            Text(
              title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
