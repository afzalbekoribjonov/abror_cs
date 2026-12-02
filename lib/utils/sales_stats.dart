import '../models/measure_unit.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_payment.dart';
import 'dashboard_stats.dart';
import 'date_utils.dart';
import 'delivery_stats.dart';
import 'money.dart';
import 'staff_stats.dart' show formatUnitVolume;
import 'wash_stats.dart';

// ---------------------------------------------------------------------------
// Hajmni yozish
// ---------------------------------------------------------------------------

/// Hajm bo'laklari: ["45 m²", "5 dona", "3 m", "2 ta o'lchanmagan"].
List<String> volumeParts(ItemVolume v) {
  final measured = v.volumes.fold<int>(0, (s, x) => s + x.itemCount);
  final unmeasured = v.itemCount - measured;
  return [
    for (final x in v.volumes) formatUnitVolume(x.quantity, x.unit),
    if (unmeasured > 0) '$unmeasured ta o\'lchanmagan',
  ];
}

/// "45 m² | 5 dona | 3 m". Bo'sh bo'lsa - [empty].
String volumeLine(ItemVolume v, {String empty = '—'}) {
  final parts = volumeParts(v);
  return parts.isEmpty ? empty : parts.join(' | ');
}

// ---------------------------------------------------------------------------
// Savdo
// ---------------------------------------------------------------------------

/// Bitta xizmatning bitta o'lchov birligidagi savdosi - "Yakandoz
/// (kichik) - 5 ta".
class SalesLine {
  const SalesLine({
    required this.unit,
    required this.quantity,
    required this.itemCount,
    required this.revenue,
  });

  /// null - o'lchanmagan xizmatlar.
  final MeasureUnit? unit;
  final double quantity;
  final int itemCount;
  final double revenue;

  /// Xizmat nomidan keyingi izoh: "kichik", "katta" yoki "o'lchanmagan".
  String? get qualifier => switch (unit) {
        MeasureUnit.kichik => 'kichik',
        MeasureUnit.katta => 'katta',
        null => 'o\'lchanmagan',
        _ => null,
      };

  /// "145 m²", "5 ta", "3 dona", "2 ta".
  String get volumeLabel {
    final u = unit;
    if (u == null) return '$itemCount ta';
    if (u == MeasureUnit.kichik || u == MeasureUnit.katta) {
      return '${compactQuantity(quantity)} ta';
    }
    return formatUnitVolume(quantity, u);
  }
}

/// Bitta xizmat turining savdosi.
class ServiceSales {
  const ServiceSales({
    required this.name,
    required this.lines,
    required this.items,
  });

  final String name;

  /// O'lchov birliklari bo'yicha (m², kichik, katta, o'lchanmagan).
  final List<SalesLine> lines;

  /// Shu xizmatning barcha birliklari (batafsil ro'yxat uchun).
  final List<({Order order, OrderItem item})> items;

  int get itemCount => lines.fold<int>(0, (s, l) => s + l.itemCount);
  double get revenue => som(lines.fold<double>(0, (s, l) => s + l.revenue));

  /// Bir qatorda: "145 m² · 2 ta o'lchanmagan".
  String get volumeLabel => lines
      .map((l) => l.unit == null
          ? '${l.itemCount} ta o\'lchanmagan'
          : l.qualifier == null
              ? l.volumeLabel
              : '${l.volumeLabel} ${l.qualifier}')
      .join(' · ');
}

/// Oldindan pul olingan buyurtma.
class PrepaidOrder {
  const PrepaidOrder({
    required this.order,
    required this.amount,
    required this.lastAt,
  });

  final Order order;

  /// Topshirishdan oldin olingan jami pul.
  final double amount;
  final int lastAt;
}

/// Davrdagi savdo - "Bugungi savdo" kartasi va uning batafsil sahifasi.
///
/// Savdo - SEXGA KELGAN buyurtmalar bo'yicha: o'zi kelgan mijozda
/// buyurtma yaratilgan kun, olib kelinadiganida - sexga qabul qilingan
/// kun (qarang: [workshopArrivalOf]). "Yangi zakaz" esa shu davrda
/// YARATILGAN buyurtmalar soni.
class SalesSummary {
  const SalesSummary({
    required this.newOrders,
    required this.arrived,
    required this.services,
    required this.prepaid,
  });

  /// Shu davrda qabul qilingan (yaratilgan) buyurtmalar.
  final List<Order> newOrders;

  /// Shu davrda sexga kelgan buyurtmalar - savdo shulardan.
  final List<Order> arrived;

  /// Xizmatlar bo'yicha - eng katta tushum birinchi.
  final List<ServiceSales> services;

  /// Oldindan pul olingan buyurtmalar.
  final List<PrepaidOrder> prepaid;

  /// Jami savdo - kelgan xizmatlar narxi.
  double get total => som(services.fold<double>(0, (s, x) => s + x.revenue));

  /// Shu buyurtmalardagi chegirmalar.
  double get discount =>
      som(arrived.fold<double>(0, (s, o) => s + o.discountAmount));

  double get prepaidTotal =>
      som(prepaid.fold<double>(0, (s, p) => s + p.amount));

  int get itemCount => services.fold<int>(0, (s, x) => s + x.itemCount);

  /// Uy sahifasidagi qisqa qatorlar: har bir xizmat va birligi alohida -
  /// "Gilam · 145 m²", "Yakandoz (kichik) · 5 ta".
  List<({String name, String value, double revenue})> get rows => [
        for (final s in services)
          for (final l in s.lines)
            (
              name: l.qualifier == null ? s.name : '${s.name} (${l.qualifier})',
              value: l.volumeLabel,
              revenue: l.revenue,
            ),
      ];
}

/// Nom bo'yicha guruhlash kaliti va ko'rinishi.
class _Names {
  final _display = <String, String>{};

  String keyOf(String raw) {
    final name = raw.trim().isEmpty ? 'Xizmat' : raw.trim();
    final key = name.toLowerCase();
    final current = _display[key];
    // Bosh harf bilan yozilgan variant afzal.
    if (current == null ||
        (current[0] == current[0].toLowerCase() &&
            name[0] != name[0].toLowerCase())) {
      _display[key] = name;
    }
    return key;
  }

  String display(String key) {
    final n = _display[key] ?? key;
    return n[0].toUpperCase() + n.substring(1);
  }
}

SalesSummary salesSummaryOf(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  final newOrders = <Order>[];
  final arrived = <Order>[];
  for (final order in orders) {
    if (order.isCancelled) continue;
    if (isWithinRange(order.createdAt, start, end)) newOrders.add(order);
    final at = workshopArrivalOf(order);
    if (at != null && isWithinRange(at, start, end)) arrived.add(order);
  }
  newOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  arrived.sort((a, b) =>
      (workshopArrivalOf(b) ?? 0).compareTo(workshopArrivalOf(a) ?? 0));

  final names = _Names();
  final byService = <String, List<({Order order, OrderItem item})>>{};
  for (final order in arrived) {
    for (final item in order.items) {
      (byService[names.keyOf(item.productName)] ??= [])
          .add((order: order, item: item));
    }
  }

  final services = <ServiceSales>[];
  for (final entry in byService.entries) {
    final byUnit = <MeasureUnit?, List<OrderItem>>{};
    for (final x in entry.value) {
      final measured = x.item.unit != null && x.item.quantity > 0;
      (byUnit[measured ? x.item.unit : null] ??= []).add(x.item);
    }
    final lines = <SalesLine>[
      for (final unit in [...MeasureUnit.values, null])
        if (byUnit[unit] != null)
          SalesLine(
            unit: unit,
            quantity: byUnit[unit]!.fold<double>(0, (s, i) => s + i.quantity),
            itemCount: byUnit[unit]!.length,
            revenue: som(byUnit[unit]!.fold<double>(0, (s, i) => s + i.price)),
          ),
    ];
    services.add(ServiceSales(
      name: names.display(entry.key),
      lines: lines,
      items: entry.value,
    ));
  }
  services.sort((a, b) {
    final byRevenue = b.revenue.compareTo(a.revenue);
    return byRevenue != 0 ? byRevenue : b.itemCount.compareTo(a.itemCount);
  });

  // Oldindan to'lov: savdoga kirgan yoki shu davrda qabul qilingan
  // buyurtmalardan topshirishdan OLDIN pul olinganlari.
  final seen = <int>{};
  final prepaid = <PrepaidOrder>[];
  for (final order in [...arrived, ...newOrders]) {
    if (!seen.add(order.id)) continue;
    final advances =
        order.payments.where((p) => p.kind == PaymentKind.advance).toList();
    final amount = som(advances.fold<double>(0, (s, p) => s + p.amount));
    if (!hasMoney(amount)) continue;
    prepaid.add(PrepaidOrder(
      order: order,
      amount: amount,
      lastAt: advances.fold<int>(0, (m, p) => p.at > m ? p.at : m),
    ));
  }
  prepaid.sort((a, b) => b.lastAt.compareTo(a.lastAt));

  return SalesSummary(
    newOrders: newOrders,
    arrived: arrived,
    services: services,
    prepaid: prepaid,
  );
}

// ---------------------------------------------------------------------------
// Ishxona faoliyati
// ---------------------------------------------------------------------------

/// Sexning tanlangan davrdagi ishi.
class WorkshopActivity {
  const WorkshopActivity({
    required this.washLog,
    required this.packLog,
    required this.delivered,
  });

  final List<WorkLogEntry> washLog;
  final List<WorkLogEntry> packLog;

  /// Shu davrda mijozga topshirilgan buyurtmalar.
  final List<Order> delivered;

  ItemVolume get washed => volumeOfItems(washLog.map((e) => e.item));
  ItemVolume get packed => volumeOfItems(packLog.map((e) => e.item));

  /// Topshirilgan buyurtmalar summasi (chegirmadan keyin).
  double get deliveredTotal =>
      som(delivered.fold<double>(0, (s, o) => s + o.payableTotal));
}

WorkshopActivity workshopActivityOf(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  return WorkshopActivity(
    washLog: workLogForRange(orders, start, end, stage: WorkStage.yuvildi),
    packLog: workLogForRange(orders, start, end, stage: WorkStage.qadoqlandi),
    delivered: deliveredBetween(orders, start, end)
        .where((o) => !o.isCancelled)
        .toList()
      ..sort((a, b) => b.deliveredAt!.compareTo(a.deliveredAt!)),
  );
}

/// Hozir yuvish navbatida turgan xizmatlar (sexdagi, hali yuvilmagan).
ItemVolume washQueueOf(List<Order> orders) =>
    pipelineOf(orders, DateTime.now()).washingVolume;
