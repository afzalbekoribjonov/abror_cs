import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../theme/app_colors.dart';
import '../../utils/dashboard_stats.dart' show workshopArrivalOf;
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../utils/sales_stats.dart';
import '../../widgets/metric_list.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';
import '../orders/order_detail_screen.dart';

/// "Bugungi savdo" batafsil: har bir xizmatdan qancha hajm kelgani va
/// qancha savdo hisoblangani, oldindan pul olingan buyurtmalar va shu
/// davrda qabul qilingan buyurtmalar raqamlari.
class SalesDetailScreen extends StatefulWidget {
  const SalesDetailScreen({
    super.key,
    required this.selection,
    required this.source,
    required this.currentUserId,
    required this.currentUserName,
  });

  final PeriodSelection selection;

  /// Davr buyurtmalari (faol + davrda yaratilgan, kelgan, topshirilgan).
  final Stream<List<Order>> Function(DateTime start, DateTime end) source;
  final String currentUserId;
  final String currentUserName;

  @override
  State<SalesDetailScreen> createState() => _SalesDetailScreenState();
}

class _SalesDetailScreenState extends State<SalesDetailScreen> {
  late PeriodSelection _selection = widget.selection;
  late Stream<List<Order>> _stream = _build();

  Stream<List<Order>> _build() =>
      widget.source(_selection.start, _selection.end);

  void _onPeriod(PeriodSelection s) => setState(() {
        _selection = s;
        _stream = _build();
      });

  void _openOrder(Order order) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => OrderDetailScreen(
        orderId: order.id,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        access: const StaffAccess.admin(),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Savdo')),
      body: StreamBuilder<List<Order>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StreamErrorView(
              error: snapshot.error!,
              onRetry: () => setState(() => _stream = _build()),
            );
          }
          final orders = snapshot.data;
          final summary = orders == null
              ? null
              : salesSummaryOf(orders, _selection.start, _selection.end);
          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 8, 16, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              PeriodPickerBar(selection: _selection, onChanged: _onPeriod),
              const SizedBox(height: 14),
              if (summary == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                ..._content(summary),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _content(SalesSummary s) {
    final theme = Theme.of(context);
    return [
      ReportHero(
        icon: Icons.trending_up_rounded,
        caption: 'Jami savdo · ${_selection.fullLabel}',
        value: fmtSom(s.total),
        chips: [
          HeroChip(
            icon: Icons.note_add_rounded,
            label: 'Yangi zakaz ${s.newOrders.length} ta',
          ),
          HeroChip(
            icon: Icons.move_to_inbox_rounded,
            label: 'Sexga keldi ${s.arrived.length} ta',
          ),
          if (s.prepaidTotal > 0)
            HeroChip(
              icon: Icons.payments_rounded,
              label: 'Oldindan ${formatAmount(s.prepaidTotal)}',
            ),
        ],
        stats: [
          HeroStat(value: '${s.itemCount}', label: 'Xizmat'),
          HeroStat(value: '${s.services.length}', label: 'Xizmat turi'),
          HeroStat(
            value: s.discount > 0 ? formatAmount(s.discount) : '0',
            label: 'Chegirma',
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        'Savdo - shu davrda sexga kelgan buyurtmalar bo\'yicha: o\'zi '
        'kelgan mijozda qabul qilingan kun, olib kelinganida - sexga '
        'keltirilgan kun.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 20),
      const SectionTitle(title: 'Xizmatlar bo\'yicha'),
      if (s.services.isEmpty)
        const _Empty(text: 'Bu davrda sexga xizmat kelmagan')
      else
        ResponsiveCards(
          minCardWidth: 340,
          maxColumns: 2,
          children: [
            for (final service in s.services)
              _ServiceCard(service: service, total: s.total),
          ],
        ),
      const SizedBox(height: 22),
      SectionTitle(
        title: 'Oldindan to\'lov olinganlar',
        subtitle: s.prepaid.isEmpty
            ? null
            : '${s.prepaid.length} ta buyurtma · ${fmtSom(s.prepaidTotal)}',
      ),
      if (s.prepaid.isEmpty)
        const _Empty(text: 'Oldindan pul olingan buyurtma yo\'q')
      else
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < s.prepaid.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 16, color: context.colorBorder),
                MetricRow(
                  icon: Icons.tag_rounded,
                  color: AppColors.success,
                  label: '${s.prepaid[i].order.code} · '
                      '${s.prepaid[i].order.customerName}',
                  caption: _prepaidCaption(s.prepaid[i]),
                  value: fmtSom(s.prepaid[i].amount),
                  valueColor: AppColors.success,
                  onTap: () => _openOrder(s.prepaid[i].order),
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: 22),
      SectionTitle(
        title: 'Qabul qilingan buyurtmalar',
        subtitle: '${s.newOrders.length} ta yangi zakaz',
      ),
      if (s.newOrders.isEmpty)
        const _Empty(text: 'Bu davrda yangi buyurtma qabul qilinmagan')
      else
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < s.newOrders.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 16, color: context.colorBorder),
                MetricRow(
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.primary,
                  label: '${s.newOrders[i].code} · '
                      '${s.newOrders[i].customerName}',
                  caption: _orderCaption(s.newOrders[i]),
                  value: s.newOrders[i].totalPrice > 0
                      ? fmtSom(s.newOrders[i].payableTotal)
                      : 'o\'lchanmagan',
                  dense: true,
                  onTap: () => _openOrder(s.newOrders[i]),
                ),
              ],
            ],
          ),
        ),
    ];
  }

  String _prepaidCaption(PrepaidOrder p) {
    final at = DateTime.fromMillisecondsSinceEpoch(p.lastAt);
    final rest = p.order.remainingAmount;
    return [
      '${dayLabel(at)}, ${timeLabel(at)}',
      if (rest > 0) 'qoldi ${fmtSom(rest)}' else 'to\'liq to\'langan',
    ].join(' · ');
  }

  String _orderCaption(Order o) {
    final created = DateTime.fromMillisecondsSinceEpoch(o.createdAt);
    final arrival = workshopArrivalOf(o);
    return [
      '${o.items.length} ta xizmat',
      timeLabel(created),
      if (arrival == null) 'olib kelinishi kerak',
    ].join(' · ');
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.total});

  final ServiceSales service;
  final double total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = total <= 0 ? 0.0 : (service.revenue / total).clamp(0.0, 1.0);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${service.itemCount} ta · '
                        '${(share * 100).toStringAsFixed(share < 0.1 ? 1 : 0)}% savdo',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      fmtSom(service.revenue),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 5,
                color: AppColors.success,
                backgroundColor: context.colorSurfaceMuted,
              ),
            ),
          ),
          const SizedBox(height: 6),
          for (final line in service.lines)
            MetricRow(
              color: line.unit == null
                  ? AppColors.warning
                  : AppColors.statusWashing,
              label: line.qualifier == null
                  ? line.volumeLabel
                  : '${line.volumeLabel} · ${line.qualifier}',
              caption: line.unit == null
                  ? 'narxi o\'lchangach chiqadi'
                  : '${line.itemCount} ta xizmat',
              value: fmtSom(line.revenue),
              dense: true,
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
