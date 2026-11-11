import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/order_item.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../widgets/order_card.dart';
import '../../widgets/stream_error_view.dart';
import 'dashboard_widgets.dart';

/// Bosh sahifadagi ko'rsatkich ustiga bosilganda ochiladigan ro'yxat.
///
/// Ro'yxat jonli: ochiq turganda buyurtma holati o'zgarsa (masalan
/// yuvilib bo'lsa) u darhol yangilanadi yoki ro'yxatdan chiqadi. Ma'lumot
/// yangi so'rov bilan emas, bosh sahifa allaqachon kuzatayotgan umumiy
/// oqimdan olinadi - qo'shimcha trafik yo'q.
///
/// Har bir buyurtma kartasining pastida - shu ro'yxatga tegishli
/// xizmatlari alohida kichik kartalarda ([ItemMiniCard]).
class DashboardOrdersScreen extends StatefulWidget {
  const DashboardOrdersScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.source,
    required this.select,
    required this.currentUserId,
    required this.currentUserName,
    this.itemsOf,
    this.emptyText = 'Hozircha bu yerda buyurtma yo\'q',
    this.access = const StaffAccess.admin(),
    this.section,
    this.footerOf,
  });

  final String title;
  final IconData icon;
  final Color color;

  /// Ma'lumot manbai (umumiy, keshlangan oqim).
  final Stream<List<Order>> Function() source;

  /// Manbadan shu ro'yxatga tegishli buyurtmalarni tanlaydi.
  final List<Order> Function(List<Order> orders) select;

  /// Kartada ko'rsatiladigan xizmatlar. Berilmasa - topshirilmagan
  /// barcha xizmatlar.
  final List<OrderItem> Function(Order order)? itemsOf;

  final String currentUserId;
  final String currentUserName;
  final String emptyText;

  /// Kartadan ochilgan buyurtmadagi vakolatlar (bosh sahifadan -
  /// boshqaruvchi).
  final StaffAccess access;
  final WorkSection? section;

  /// Kartaning pastki qismi - berilsa xizmatlar o'rniga shu chiqadi.
  final Widget? Function(Order order)? footerOf;

  @override
  State<DashboardOrdersScreen> createState() => _DashboardOrdersScreenState();
}

class _DashboardOrdersScreenState extends State<DashboardOrdersScreen> {
  late Stream<List<Order>> _stream = widget.source();
  String _query = '';

  void _retry() => setState(() => _stream = widget.source());

  List<OrderItem> _items(Order order) {
    final pick = widget.itemsOf;
    if (pick != null) return pick(order);
    return order.items.where((i) => !i.isDelivered).toList();
  }

  bool _matches(Order order) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return order.customerName.toLowerCase().contains(q) ||
        order.address.toLowerCase().contains(q) ||
        '${order.id}' == q.replaceAll('#', '') ||
        (digits.length >= 3 && order.customerPhone.contains(digits));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: StreamBuilder<List<Order>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StreamErrorView(error: snapshot.error!, onRetry: _retry);
          }
          final all = snapshot.data;
          if (all == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final selected = widget.select(all);
          final visible = selected.where(_matches).toList();
          final itemCount =
              selected.fold<int>(0, (sum, o) => sum + _items(o).length);

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 12, 16, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(widget.icon, color: widget.color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${selected.length} ta buyurtma'
                      '${itemCount > 0 ? ' · $itemCount ta xizmat' : ''}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (selected.length > 4) ...[
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Ism, raqam yoki manzil',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (visible.isEmpty)
                DashEmpty(
                  icon: Icons.inbox_outlined,
                  text: selected.isEmpty ? widget.emptyText : 'Topilmadi',
                )
              else
                for (final order in visible) ...[
                  OrderCard(
                    order: order,
                    currentUserId: widget.currentUserId,
                    currentUserName: widget.currentUserName,
                    access: widget.access,
                    section: widget.section,
                    footer: _footer(order),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          );
        },
      ),
    );
  }

  Widget? _footer(Order order) {
    final custom = widget.footerOf;
    if (custom != null) return custom(order);
    final items = _items(order);
    if (items.isEmpty) return null;
    return ItemMiniList(items: items);
  }
}
