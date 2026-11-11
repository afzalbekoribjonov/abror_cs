import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/wash_stats.dart';
import '../../widgets/stream_error_view.dart';
import 'work_log_list_screen.dart';

/// "Bugun" ekrani - aynan bugun yuvilgan (yoki qadoqlangan) xizmatlar
/// statistikasi, XIZMAT TURI bo'yicha: nechta gilam, nechta yakandoz va
/// har birida qancha hajm. Tur ustiga bosilsa o'sha turdagi xizmatlar
/// ro'yxati ochiladi.
///
/// Hisob buyurtma yaratilgan sanaga emas, xizmatning tarixdagi holat
/// o'tishiga qarab olib boriladi - ya'ni ish aynan bugun bajarilgan
/// bo'lsa shu yerda ko'rinadi. Qayta yuvilgan xizmat qayta sanalmaydi.
class DailyWorkScreen extends StatefulWidget {
  const DailyWorkScreen({
    super.key,
    required this.stage,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
  });

  final WorkStage stage;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;
  final WorkSection? section;

  @override
  State<DailyWorkScreen> createState() => _DailyWorkScreenState();
}

class _DailyWorkScreenState extends State<DailyWorkScreen> {
  final _service = OrderService();
  // Bir marta yaratilib saqlanadi - build() ichida chaqirilsa har bir
  // qayta chizishda oqim yangilanib, ro'yxat "yuklanmoqda"ga qaytardi.
  late Stream<List<Order>> _ordersStream = _service.streamWorkdayOrders();

  Color get _accent => widget.stage == WorkStage.yuvildi
      ? AppColors.statusWashing
      : AppColors.statusReadyDelivery;

  IconData get _icon => widget.stage == WorkStage.yuvildi
      ? Icons.local_laundry_service_rounded
      : Icons.inventory_2_rounded;

  void _retry() => setState(() {
        _service.retryAllOrders();
        _ordersStream = _service.streamWorkdayOrders();
      });

  void _openList(List<WorkLogEntry> entries, {String? product}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WorkLogListScreen(
          title: '${widget.stage.title} — bugun',
          entries: entries,
          stage: widget.stage,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          access: widget.access,
          initialProduct: product,
          section: widget.section,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text('Bugun — ${widget.stage.title.toLowerCase()}')),
      body: StreamBuilder<List<Order>>(
        stream: _ordersStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StreamErrorView(error: snapshot.error!, onRetry: _retry);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final now = DateTime.now();
          final entries = workLogForRange(
            snapshot.data!,
            startOfDay(now),
            endOfDay(now),
            stage: widget.stage,
          );
          final stats = aggregateWorkLog(entries);
          final products = aggregateByProduct(entries);

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 24 + MediaQuery.of(context).padding.bottom),
            children: [
              _TodayBanner(
                icon: _icon,
                accent: _accent,
                stage: widget.stage,
                totalItems: stats.totalItems,
                orderCount: entries.map((e) => e.order.id).toSet().length,
              ),
              const SizedBox(height: 18),
              Text(
                'Xizmat turi bo\'yicha',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (stats.isEmpty)
                _EmptyNote(
                  text:
                      'Bugun hali ${widget.stage.title.toLowerCase()} xizmat yo\'q',
                )
              else ...[
                // Faqat bugun ishi bo'lgan turlar chiqadi.
                ...products.map(
                  (p) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _VolumeCard(
                      accent: _accent,
                      icon: _icon,
                      title: p.productName,
                      subtitle: '${p.itemCount} ta xizmat'
                          '${p.unmeasuredItems > 0 ? ' · ${p.unmeasuredItems} tasi o\'lchanmagan' : ''}',
                      value: p.volumeLabel.isEmpty ? '—' : p.volumeLabel,
                      onTap: () => _openList(entries, product: p.productName),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _accent),
                    onPressed: () => _openList(entries),
                    icon: const Icon(Icons.list_alt_rounded),
                    label: const Text('Ro\'yxatni ko\'rish'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TodayBanner extends StatelessWidget {
  const _TodayBanner({
    required this.icon,
    required this.accent,
    required this.stage,
    required this.totalItems,
    required this.orderCount,
  });

  final IconData icon;
  final Color accent;
  final WorkStage stage;
  final int totalItems;
  final int orderCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent, accent.withValues(alpha: 0.72)],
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
              Icon(icon, color: Colors.white, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bugun · ${dayWithWeekdayLabel(DateTime.now())}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '$totalItems ta xizmat',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            totalItems == 0
                ? 'Hali ${stage.title.toLowerCase()} xizmat yo\'q'
                : '$orderCount ta buyurtmadan · bugun ${stage.verb}',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _VolumeCard extends StatelessWidget {
  const _VolumeCard({
    required this.accent,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final Color accent;
  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: context.colorSurfaceMuted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colorBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}
