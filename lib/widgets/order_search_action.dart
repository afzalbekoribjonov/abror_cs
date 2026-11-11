import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/order.dart';
import '../models/staff_access.dart';
import '../models/work_section.dart';
import '../theme/app_colors.dart';
import '../services/order_service.dart';
import '../screens/dashboard/dashboard_widgets.dart';
import '../utils/phone.dart';
import '../utils/search_visibility.dart';
import '../utils/warehouse.dart';
import 'order_card.dart';
import 'status_chip.dart';

/// AppBar'ga qo'yiladigan qidiruv tugmasi - buyurtma ID raqami yoki mijoz
/// telefon raqami bo'yicha tezda topib, natija(lar)ni qisqa karta sifatida
/// ko'rsatadi (bosilsa to'liq ma'lumot ochiladi).
///
/// Avval qurilmadagi ochiq buyurtmalar tekshiriladi (natija bir zumda),
/// so'ng Firebase'dan aniq so'rov yuboriladi - shu sabab allaqachon
/// yetkazilgan eski buyurtmalar ham topiladi.
class OrderSearchAction extends StatelessWidget {
  const OrderSearchAction({
    super.key,
    required this.orders,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
    this.warehouseOnly = false,
  });

  final List<Order> orders;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;
  final WorkSection? section;

  /// Omborxona bo'limidagi qidiruv - faqat omborxonadagi buyurtmalar.
  final bool warehouseOnly;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Qidiruv',
      icon: const Icon(Icons.search_rounded),
      onPressed: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => _OrderSearchSheet(
          orders: orders,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          access: access,
          section: section,
          warehouseOnly: warehouseOnly,
        ),
      ),
    );
  }
}

class _OrderSearchSheet extends StatefulWidget {
  const _OrderSearchSheet({
    required this.orders,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
    this.warehouseOnly = false,
  });

  final List<Order> orders;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;
  final WorkSection? section;

  /// Omborxona bo'limidagi qidiruv - faqat omborxonadagi buyurtmalar.
  final bool warehouseOnly;

  @override
  State<_OrderSearchSheet> createState() => _OrderSearchSheetState();
}

class _OrderSearchSheetState extends State<_OrderSearchSheet> {
  final _ctrl = TextEditingController();
  final _service = OrderService();

  int _mode = 0; // 0 = ID, 1 = Telefon
  List<Order> _results = const [];
  bool _searched = false;
  bool _loading = false;

  /// Har bir qidiruvga o'z raqami beriladi - sekin kelgan eski javob
  /// yangisining natijasini bosib ketmasligi uchun.
  int _requestId = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _setMode(int mode) {
    setState(() {
      _mode = mode;
      _ctrl.clear();
      _results = const [];
      _searched = false;
      _loading = false;
      _requestId++;
    });
  }

  /// Qidiruv ikki bosqichda ishlaydi:
  ///  1. Qurilmadagi ochiq buyurtmalar ustida - natija bir zumda chiqadi;
  ///  2. Firebase'dan aniq so'rov - tugallangan (arxivdagi) buyurtmalar
  ///     ham topilsin. Ilova endi butun tarixni xotirada saqlamaydi, shu
  ///     sabab bu bosqichsiz eski buyurtma topilmay qolardi.
  void _search(String value) {
    final query = value.trim();
    final requestId = ++_requestId;

    final local = _scoped(_localMatches(query));
    setState(() {
      _searched = query.isNotEmpty;
      _results = local;
      _loading = false;
    });
    if (query.isEmpty) return;

    if (_mode == 0) {
      final id = int.tryParse(query);
      if (id == null) return;
      setState(() => _loading = true);
      _service.fetchOrderById(id).then((order) {
        if (!mounted || requestId != _requestId) return;
        setState(() {
          _loading = false;
          if (order != null) _results = _merge(local, [order]);
        });
      });
      return;
    }

    final digits = digitsOnly(query);
    if (!isCompletePhone(digits)) return;
    setState(() => _loading = true);
    _service.streamOrdersByPhone(digits).first.then((orders) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _results = _merge(local, orders);
      });
    }).catchError((Object _) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _loading = false);
    });
  }

  List<Order> _localMatches(String query) {
    if (query.isEmpty) return const [];
    if (_mode == 0) {
      final id = int.tryParse(query);
      return id == null
          ? const []
          : widget.orders.where((o) => o.id == id).toList();
    }
    // Foydalanuvchi "+998" bilan yozsa ham, yozmasa ham, mahalliy
    // raqamning istalgan qismidan qidira olishi uchun to'g'ridan-to'g'ri
    // raqamlar bo'yicha (kanonizatsiyasiz) qidiriladi.
    final digits = digitsOnly(query);
    return digits.length < 5
        ? const []
        : widget.orders
            .where((o) => digitsOnly(o.customerPhone).contains(digits))
            .toList();
  }

  /// Ikki ro'yxatni id bo'yicha takrorlanmasdan birlashtiradi
  /// (yangi buyurtma birinchi).
  List<Order> _merge(List<Order> a, List<Order> b) {
    final byId = <int, Order>{};
    for (final order in [...a, ...b]) {
      byId[order.id] = order;
    }
    return _scoped(byId.values.toList()..sort((x, y) => y.id.compareTo(x.id)));
  }

  /// Xodim bo'limdan turib qidirganda natija cheklangan ko'rinishda:
  /// faqat vakolatli bo'limlaridagi xizmatlar, narx va summalarsiz.
  /// Boshqaruvchi va omborxona bo'limidagi qidiruv to'liq ko'rinishda.
  bool get _restricted => !widget.access.isAdmin && !widget.warehouseOnly;

  /// Qidiruv qamrovi - qoidasi `scopeSearchResults` da.
  List<Order> _scoped(List<Order> orders) => scopeSearchResults(
        orders,
        warehouseOnly: widget.warehouseOnly,
        byId: _mode == 0,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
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
            Text('Buyurtmani qidirish', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.colorSurfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTab(
                      label: 'ID raqami',
                      selected: _mode == 0,
                      onTap: () => _setMode(0),
                    ),
                  ),
                  Expanded(
                    child: _ModeTab(
                      label: 'Telefon',
                      selected: _mode == 1,
                      onTap: () => _setMode(1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType:
                  _mode == 0 ? TextInputType.number : TextInputType.phone,
              inputFormatters: _mode == 0
                  ? [FilteringTextInputFormatter.digitsOnly]
                  : [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
              onChanged: _search,
              decoration: InputDecoration(
                labelText: _mode == 0 ? 'Buyurtma ID raqami' : 'Telefon raqami',
                hintText: _mode == 0 ? 'Masalan: 42' : '90 123 45 67',
                prefixText: _mode == 0 ? '#' : null,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        ),
                      )
                    else if (_searched && _results.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'Hech narsa topilmadi',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    for (final order in _results)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _restricted
                            ? _RestrictedResult(
                                order: order,
                                access: widget.access,
                                userId: widget.currentUserId,
                              )
                            : OrderCard(
                                order: order,
                                currentUserId: widget.currentUserId,
                                currentUserName: widget.currentUserName,
                                access: widget.access,
                                section: widget.section,
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Xodim uchun qidiruv natijasi - faqat ko'rish uchun.
///
/// Buyurtmaning faqat xodim vakolatli bo'limlarida turgan xizmatlari
/// ko'rinadi. Narx, summa, manzil va boshqa xizmatlar ko'rsatilmaydi.
/// Buyurtma ustida ishlash - bo'limning o'z ro'yxatidan.
class _RestrictedResult extends StatelessWidget {
  const _RestrictedResult({
    required this.order,
    required this.access,
    required this.userId,
  });

  final Order order;
  final StaffAccess access;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = itemsVisibleInSearch(order, access, userId: userId);
    final visible = isOrderVisibleInSearch(order, access, userId: userId);

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colorBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                order.code,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  visible ? order.customerName : '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              StatusChip(status: order.status, compact: true),
            ],
          ),
          const SizedBox(height: 9),
          if (items.isNotEmpty)
            ItemMiniList(items: items, showPrice: false)
          else
            Row(
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 16, color: context.colorTextSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    visible
                        ? 'Xizmatlari hali qo\'shilmagan'
                        : 'Bu buyurtmaning xizmatlari sizning '
                            'bo\'limlaringizda emas',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? context.colorSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: selected ? AppColors.primary : context.colorTextSecondary,
          ),
        ),
      ),
    );
  }
}
