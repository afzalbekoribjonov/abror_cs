import 'package:flutter/material.dart';

import '../../layout/adaptive_card_list.dart';
import '../../models/order.dart';
import '../../models/order_status.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../services/location_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/delivery_sort.dart';
import '../../utils/driver_assignment.dart';
import '../../widgets/count_banner.dart';
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/order_card.dart';
import '../../widgets/order_search_action.dart';
import '../../widgets/section_menu_action.dart';
import '../../widgets/ui_kit.dart';
import '../dispatch/driver_picker.dart';

/// "Yetgazma" bo'limi - transport bilan bog'liq to'rt bosqich:
///
///  * **Olib kelish** - mijozdan olib kelinishi kerak bo'lganlar;
///  * **Deyarli tayyor** - bir qismi tayyor, shu qismini hozir topshirish
///    mumkin (qolgani hali sexda);
///  * **Tayyor** - hamma xizmati tayyor;
///  * **Yetgazildi** - bugun topshirilganlari.
///
/// Oddiy dastavchi faqat o'ziga biriktirilgan buyurtmalarni ko'radi
/// ([transportVisible]); boshqaruvchi va Nazorat xodimi - hammasini,
/// kimga biriktirilgani bilan.
class YetgazmaScreen extends StatefulWidget {
  const YetgazmaScreen({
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
  State<YetgazmaScreen> createState() => _YetgazmaScreenState();
}

class _YetgazmaScreenState extends State<YetgazmaScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 4, vsync: this);

  /// Tartib "Deyarli tayyor" va "Tayyor" uchun alohida saqlanadi -
  /// dastavchik bir ro'yxatni masofa, boshqasini muddat bo'yicha
  /// ko'rishni xohlashi mumkin.
  DeliverySort _partlySort = DeliverySort.none;
  DeliverySort _readySort = DeliverySort.none;

  /// Joriy joylashuv - faqat "Masofa" tanlanganda bir marta olinadi.
  ({double lat, double lng})? _me;
  bool _locating = false;
  String? _locationError;

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _ensureLocation() async {
    if (_me != null || _locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final position = await LocationService().getCurrentLocation();
      if (!mounted) return;
      setState(() => _me = (lat: position.latitude, lng: position.longitude));
    } on LocationFailure catch (e) {
      if (mounted) setState(() => _locationError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _locationError = 'Joylashuvni aniqlab bo\'lmadi.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _onSortChanged(bool partly, DeliverySort sort) {
    setState(() {
      if (partly) {
        _partlySort = sort;
      } else {
        _readySort = sort;
      }
    });
    if (sort.needsLocation) _ensureLocation();
  }

  /// Ro'yxatdagi har bir buyurtmagacha bo'lgan masofa.
  Map<int, double> _distancesFor(List<Order> orders) {
    final me = _me;
    if (me == null) return const {};
    final result = <int, double>{};
    for (final order in orders) {
      final km = distanceToOrder(order, me.lat, me.lng);
      if (km != null) result[order.id] = km;
    }
    return result;
  }

  Future<void> _openRoute(List<Order> orders) async {
    final points = [
      for (final o in orders)
        if (o.hasPickupLocation) (lat: o.pickupLat!, lng: o.pickupLng!),
    ];
    try {
      await LocationService().openRoute(points);
    } on LocationFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = transportVisible(
      widget.orders,
      access: widget.access,
      userId: widget.currentUserId,
    );
    final pickup =
        orders.where((o) => o.status == OrderStatus.olibKelish).toList();
    // Bir qismi tayyor - qolgani hali sexda.
    final partly = orders.where((o) => o.isPartlyReady).toList();
    final ready =
        orders.where((o) => o.status == OrderStatus.yetgazishgaTayyor).toList();
    final deliveredToday = orders
        .where((o) =>
            o.status == OrderStatus.yetgazildi &&
            o.deliveredAt != null &&
            isToday(o.deliveredAt!))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Yetgazma',
          employeeName: widget.currentUserName,
          access: widget.access,
          icon: Icons.local_shipping_rounded,
          color: AppColors.statusDelivered,
        ),
        actions: [
          OrderSearchAction(
            orders: orders,
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
            section: WorkSection.yetgazma,
          ),
          AdminPanelAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
          SectionMenuAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          indicatorPadding: const EdgeInsets.symmetric(vertical: 5),
          splashBorderRadius: BorderRadius.circular(12),
          tabs: [
            Tab(text: 'Olib kelish · ${pickup.length}'),
            Tab(text: 'Tayyor · ${ready.length}'),
            Tab(text: 'Yetgazildi · ${deliveredToday.length}'),
            // Kundalik ish emas - eng oxirida turadi.
            Tab(text: 'Deyarli tayyor · ${partly.length}'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildList(pickup, 'Olib kelinishi kerak bo\'lgan buyurtma yo\'q',
              stage: DriverStage.pickup),
          _buildSortedList(
            orders: ready,
            sort: _readySort,
            onSortChanged: (s) => _onSortChanged(false, s),
            emptyText: 'Yetgazishga tayyor buyurtma yo\'q',
          ),
          _buildList(deliveredToday, 'Bugun hali yetgazilgan buyurtma yo\'q'),
          _buildSortedList(
            orders: partly,
            sort: _partlySort,
            onSortChanged: (s) => _onSortChanged(true, s),
            emptyText: 'Qisman tayyor buyurtma yo\'q',
          ),
        ],
      ),
    );
  }

  /// Kartada kimga biriktirilgani - faqat hammasini ko'radigan xodimga
  /// (dastavchiga o'zi biriktirilgani ma'lum).
  DriverStage? _tagStage(DriverStage stage) =>
      seesAllTransport(widget.access) ? stage : null;

  Widget _buildList(List<Order> orders, String emptyText,
      {DriverStage? stage}) {
    return _OrderList(
      orders: orders,
      distances: const {},
      driverStage: stage == null ? null : _tagStage(stage),
      currentUserId: widget.currentUserId,
      currentUserName: widget.currentUserName,
      access: widget.access,
      emptyText: emptyText,
    );
  }

  /// Filtr tugmalari bilan ro'yxat - "Deyarli tayyor" va "Tayyor" uchun.
  Widget _buildSortedList({
    required List<Order> orders,
    required DeliverySort sort,
    required ValueChanged<DeliverySort> onSortChanged,
    required String emptyText,
  }) {
    final distances = sort == DeliverySort.distance
        ? _distancesFor(orders)
        : const <int, double>{};
    final sorted = sortOrders(orders, sort, distances: distances);
    final showDistance = sort == DeliverySort.distance && _me != null;

    return Column(
      children: [
        _SortBar(
          selected: sort,
          onChanged: onSortChanged,
          busy: _locating,
        ),
        if (sort == DeliverySort.distance) ...[
          if (_locationError != null)
            _Notice(
              icon: Icons.location_off_rounded,
              color: AppColors.danger,
              text: _locationError!,
              actionLabel: 'Qayta urinish',
              onAction: _ensureLocation,
            )
          else if (_locating)
            const _Notice(
              icon: Icons.my_location_rounded,
              color: AppColors.primary,
              text: 'Joylashuv aniqlanmoqda...',
            )
          else if (_me != null && distances.isNotEmpty)
            _Notice(
              icon: Icons.route_rounded,
              color: AppColors.primary,
              text: '${distances.length} ta manzil eng yaqinidan saralandi',
              actionLabel: 'Xaritada ochish',
              onAction: () => _openRoute(sorted),
            ),
        ],
        Expanded(
          child: _OrderList(
            orders: sorted,
            distances: showDistance ? distances : const {},
            driverStage: _tagStage(DriverStage.delivery),
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
            emptyText: emptyText,
          ),
        ),
      ],
    );
  }
}

/// Tartib tanlash qatori - gorizontal aylanadigan tugmalar.
class _SortBar extends StatelessWidget {
  const _SortBar({
    required this.selected,
    required this.onChanged,
    required this.busy,
  });

  final DeliverySort selected;
  final ValueChanged<DeliverySort> onChanged;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        itemCount: DeliverySort.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final sort = DeliverySort.values[index];
          final active = sort == selected;
          return _SortChip(
            label: sort.label,
            active: active,
            loading: busy && active && sort.needsLocation,
            onTap: () => onChanged(sort),
          );
        },
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.active,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.primary : context.colorSurfaceMuted,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading) ...[
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                ),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : context.colorTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ro'yxat tepasidagi qisqa eslatma qatori.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      padding: const EdgeInsets.fromLTRB(11, 8, 6, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onAction,
              child: Text(actionLabel!, style: const TextStyle(fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({
    required this.orders,
    required this.distances,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    required this.emptyText,
    this.driverStage,
  });

  final List<Order> orders;

  /// Buyurtma ID -> masofa (km). Bo'sh bo'lsa kartada masofa chiqmaydi.
  final Map<int, double> distances;

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;
  final String emptyText;

  /// Berilsa kartada shu bosqich dastavchisi ko'rsatiladi.
  final DriverStage? driverStage;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return EmptyState(
        icon: Icons.local_shipping_outlined,
        title: emptyText,
      );
    }
    return AdaptiveCardList(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
      header: Align(
        alignment: Alignment.centerLeft,
        child: CountBanner(count: orders.length),
      ),
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        return OrderCard(
          order: order,
          currentUserId: currentUserId,
          currentUserName: currentUserName,
          access: access,
          section: WorkSection.yetgazma,
          distanceKm: distances[order.id],
          accessory: driverStage == null
              ? null
              : DriverPill(order: order, stage: driverStage!),
        );
      },
    );
  }
}

/// Pastki menyudagi belgi: ish kutayotgan buyurtmalar soni.
int yetgazmaTabBadgeCount(List<Order> orders) => orders
    .where((o) =>
        o.status == OrderStatus.olibKelish ||
        o.status == OrderStatus.yetgazishgaTayyor ||
        o.isPartlyReady)
    .length;
