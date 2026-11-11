import 'package:flutter/material.dart';

import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/wash_stats.dart';
import '../orders/order_detail_screen.dart';

/// Bosqichdan o'tgan xizmatlarning to'liq ro'yxati - XIZMAT TURI
/// bo'yicha filtrlanadi. Har bir qatorda buyurtma ID raqami, xizmat
/// raqami, hajmi va ish bajarilgan vaqt ko'rinadi; bosilsa buyurtmaning
/// to'liq sahifasi ochiladi.
class WorkLogListScreen extends StatefulWidget {
  const WorkLogListScreen({
    super.key,
    required this.title,
    required this.entries,
    required this.stage,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.initialProduct,
    this.section,
  });

  final String title;
  final List<WorkLogEntry> entries;
  final WorkStage stage;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Ekran ochilishi bilan tanlab qo'yiladigan filtr - statistika
  /// kartasidan kirilganda o'sha xizmat turi darhol tanlangan bo'ladi.
  final String? initialProduct;
  final WorkSection? section;

  @override
  State<WorkLogListScreen> createState() => _WorkLogListScreenState();
}

/// Filtr holati: barchasi yoki bitta xizmat turi.
class _Filter {
  const _Filter({this.product});

  final String? product;

  bool get isAll => product == null;

  bool matches(WorkLogEntry e) => isAll || e.item.productName.trim() == product;

  @override
  bool operator ==(Object other) =>
      other is _Filter && other.product == product;

  @override
  int get hashCode => product.hashCode;
}

class _WorkLogListScreenState extends State<WorkLogListScreen> {
  late _Filter _filter = _Filter(product: widget.initialProduct);

  Color get _accent => widget.stage == WorkStage.yuvildi
      ? AppColors.statusWashing
      : AppColors.statusReadyDelivery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final products = aggregateByProduct(widget.entries);
    final visible = widget.entries.where(_filter.matches).toList();

    // Filtr tugmalari: faqat haqiqatda ishi bo'lgan xizmat turlari.
    final filters = <({_Filter filter, String label, int count})>[
      (filter: const _Filter(), label: 'Hammasi', count: widget.entries.length),
      for (final p in products)
        (
          filter: _Filter(product: p.productName),
          label: p.productName,
          count: p.itemCount
        ),
    ];

    // Tanlangan tur bo'yicha hajm - ro'yxat tepasida ko'rinadi.
    ProductWork? selected;
    for (final p in products) {
      if (p.productName == _filter.product) selected = p;
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final f = filters[index];
                final selected = _filter == f.filter;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Text('${f.label} · ${f.count}'),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: selected ? Colors.white : context.colorTextSecondary,
                  ),
                  selectedColor: _accent,
                  onSelected: (_) => setState(() => _filter = f.filter),
                );
              },
            ),
          ),
          const Divider(height: 1),
          if (selected != null)
            _ProductSummary(work: selected, accent: _accent),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      'Bu filtr bo\'yicha xizmat yo\'q',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                        16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, index) => _WorkLogCard(
                      entry: visible[index],
                      accent: _accent,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => OrderDetailScreen(
                            orderId: visible[index].order.id,
                            currentUserId: widget.currentUserId,
                            currentUserName: widget.currentUserName,
                            access: widget.access,
                            section: widget.section,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Tanlangan xizmat turi bo'yicha bugungi yakun: nechta va qancha hajm.
class _ProductSummary extends StatelessWidget {
  const _ProductSummary({required this.work, required this.accent});

  final ProductWork work;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  work.productName,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${work.itemCount} ta xizmat'
                  '${work.unmeasuredItems > 0 ? ' · ${work.unmeasuredItems} tasi o\'lchanmagan' : ''}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            work.volumeLabel.isEmpty ? '—' : work.volumeLabel,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkLogCard extends StatelessWidget {
  const _WorkLogCard({
    required this.entry,
    required this.accent,
    required this.onTap,
  });

  final WorkLogEntry entry;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = entry.item;
    final measured = item.unit != null && item.quantity > 0;
    final at = DateTime.fromMillisecondsSinceEpoch(entry.at);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            entry.order.code,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            item.productName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (item.itemId.isNotEmpty) 'Xizmat ${item.itemId}',
                        timeLabel(at),
                        if (entry.byName.isNotEmpty) entry.byName,
                      ].join('  ·  '),
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    measured
                        ? formatVolume(item.quantity, item.unit!)
                        : 'O\'lchanmagan',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: measured ? accent : context.colorTextSecondary,
                    ),
                  ),
                  if (item.hajm.isNotEmpty)
                    Text(item.hajm, style: theme.textTheme.bodySmall),
                ],
              ),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
