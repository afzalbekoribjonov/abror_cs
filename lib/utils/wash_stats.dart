import '../models/item_status.dart';
import '../models/measure_unit.dart';
import '../models/order.dart';
import '../models/order_history_entry.dart';
import '../models/order_item.dart';
import 'date_utils.dart';

/// Sexdagi bajarilgan ish bosqichi. Har biri xizmatning tarixdagi aynan
/// bitta holat o'tishiga to'g'ri keladi.
enum WorkStage {
  /// "Yuvilmoqda → Qadoqlashda" - yuvish ishi tugagan lahza.
  yuvildi(ItemStatus.qadoqlashda, 'Yuvilgan', 'yuvildi'),

  /// "Qadoqlashda → Tayyor" - qadoqlash ishi tugagan lahza.
  qadoqlandi(ItemStatus.tayyor, 'Qadoqlangan', 'qadoqlandi');

  const WorkStage(this.toStatus, this.title, this.verb);

  /// Tarixda qidiriladigan yakuniy holat.
  final ItemStatus toStatus;

  /// Ekran sarlavhasida ishlatiladigan nom ("Yuvilgan mahsulotlar").
  final String title;

  /// Matn ichida ishlatiladigan fe'l ("bugun yuvildi").
  final String verb;
}

/// Bitta bajarilgan ish yozuvi: qaysi buyurtmaning qaysi xizmati, qachon
/// va kim tomonidan keyingi bosqichga o'tkazilgan.
class WorkLogEntry {
  const WorkLogEntry({
    required this.order,
    required this.item,
    required this.at,
    required this.byName,
    this.byEmployeeId = '',
  });

  final Order order;
  final OrderItem item;
  final int at;
  final String byName;

  /// Ishni bajargan xodim - kunlik hisobotda ish har bir xodim bo'yicha
  /// alohida jamlanadi.
  final String byEmployeeId;

  MeasureUnit? get unit => item.unit;
  double get quantity => item.quantity;
}

/// Bitta o'lchov birligi bo'yicha jamlangan hajm.
class WashVolume {
  const WashVolume({
    required this.unit,
    required this.quantity,
    required this.itemCount,
  });

  final MeasureUnit unit;

  /// Jami miqdor (masalan 148.5 m²).
  final double quantity;

  /// Shu birlikda hisoblangan xizmatlar soni.
  final int itemCount;
}

/// Tanlangan davrdagi sex ish hajmi.
class WashStats {
  const WashStats({
    required this.volumes,
    required this.totalItems,
    required this.unmeasuredItems,
  });

  /// Birlik bo'yicha jamlangan hajm - faqat noldan katta bo'lganlari.
  final List<WashVolume> volumes;

  /// Jami bajarilgan xizmat soni (o'lchanmaganlari bilan birga).
  final int totalItems;

  /// Raqamli o'lchovi yo'q (eski yoki o'lchanmagan) xizmatlar soni -
  /// hajm jamlanmasiga kirmaydi, lekin sondan tushib qolmasligi kerak.
  final int unmeasuredItems;

  bool get isEmpty => totalItems == 0;
}

/// Tanlangan davrda berilgan bosqichdan o'tgan xizmatlarni topadi.
///
/// Muhim: buyurtma yaratilgan sana bilan ish bajarilgan sana har xil
/// bo'lishi mumkin, shu sabab hisob buyurtmaning `createdAt`iga emas,
/// tarixdagi holat o'tishi vaqtiga qarab olib boriladi.
///
/// Har bir xizmat har bir bosqichda FAQAT BIR MARTA sanaladi. Qayta
/// yuvilgan gilam ikki marta ishlab chiqarilgan hisoblanmaydi: qayta ish
/// - bu bizning xatoimizni tuzatish, yangi hajm emas. Shu sabab birinchi
/// o'tish olinadi, keyingilari tashlab yuboriladi (birinchisi kechagi
/// kunda bo'lsa, bugungi qayta yuvish bugungi hisobga ham kirmaydi).
List<WorkLogEntry> workLogForRange(
  List<Order> orders,
  DateTime start,
  DateTime end, {
  required WorkStage stage,
}) {
  final result = <WorkLogEntry>[];
  final targetKey = stage.toStatus.key;

  for (final order in orders) {
    if (order.items.isEmpty || order.history.isEmpty) continue;

    // Xizmatni kaliti bo'yicha tez topish uchun.
    final itemsByKey = <String, OrderItem>{
      for (final item in order.items) item.key: item,
    };

    // Shu bosqichdan allaqachon o'tgan xizmatlar. Tarix vaqt bo'yicha
    // tartiblangan, ya'ni birinchi uchragani - haqiqiy birinchi o'tish.
    final counted = <String>{};

    for (final entry in order.history) {
      if (entry.type != 'item_status_changed') continue;
      if (entry.toStatus != targetKey) continue;

      final item = _resolveItem(itemsByKey, order.items, entry);
      if (item == null) continue;

      // Takroriy o'tish - qayta ish. Davr tekshiruvidan OLDIN
      // tashlanadi, aks holda kechagi ish bugungi hisobga tushardi.
      if (!counted.add(item.key)) continue;
      if (!isWithinRange(entry.at, start, end)) continue;

      result.add(WorkLogEntry(
        order: order,
        item: item,
        at: entry.at,
        byName: entry.byName,
        byEmployeeId: entry.byEmployeeId,
      ));
    }
  }

  // Eng so'nggi bajarilgan ish birinchi.
  result.sort((a, b) => b.at.compareTo(a.at));
  return result;
}

/// Qayta yuvishlar: xizmat qadoqlashdan qaytarilib, YANA "Yuvildi"
/// qilingan paytlar (har bir xizmatning birinchi yuvishidan keyingi
/// o'tishlari).
///
/// Bular hajm va ishbayga kirmaydi ([workLogForRange] ga qarang) - faqat
/// kim qayta yuvganini ko'rsatish uchun.
List<WorkLogEntry> rewashLogForRange(
  List<Order> orders,
  DateTime start,
  DateTime end,
) {
  final result = <WorkLogEntry>[];
  final targetKey = WorkStage.yuvildi.toStatus.key;

  for (final order in orders) {
    if (order.items.isEmpty || order.history.isEmpty) continue;
    final itemsByKey = <String, OrderItem>{
      for (final item in order.items) item.key: item,
    };
    final seen = <String>{};
    for (final entry in order.history) {
      if (entry.type != 'item_status_changed') continue;
      if (entry.toStatus != targetKey) continue;
      final item = _resolveItem(itemsByKey, order.items, entry);
      if (item == null) continue;
      // Birinchi yuvish - oddiy ish, bu yerga kirmaydi.
      if (seen.add(item.key)) continue;
      if (!isWithinRange(entry.at, start, end)) continue;
      result.add(WorkLogEntry(
        order: order,
        item: item,
        at: entry.at,
        byName: entry.byName,
        byEmployeeId: entry.byEmployeeId,
      ));
    }
  }
  result.sort((a, b) => b.at.compareTo(a.at));
  return result;
}

/// Ish yozuvlarini o'lchov birligi bo'yicha jamlaydi.
WashStats aggregateWorkLog(List<WorkLogEntry> entries) {
  final byUnit = <MeasureUnit, ({double quantity, int count})>{};
  var unmeasured = 0;

  for (final entry in entries) {
    final unit = entry.unit;
    if (unit == null || entry.quantity <= 0) {
      unmeasured++;
      continue;
    }
    final current = byUnit[unit];
    byUnit[unit] = (
      quantity: (current?.quantity ?? 0) + entry.quantity,
      count: (current?.count ?? 0) + 1,
    );
  }

  // Birliklar doim bir xil tartibda chiqishi uchun enum tartibida.
  final volumes = <WashVolume>[];
  for (final unit in MeasureUnit.values) {
    final value = byUnit[unit];
    if (value == null || value.quantity <= 0) continue;
    volumes.add(WashVolume(
      unit: unit,
      quantity: value.quantity,
      itemCount: value.count,
    ));
  }

  return WashStats(
    volumes: volumes,
    totalItems: entries.length,
    unmeasuredItems: unmeasured,
  );
}

/// Bitta xizmat turi ("Gilam", "Yakandoz") bo'yicha bajarilgan ish.
///
/// Sexda ish aynan shu tushunchada o'lchanadi: "bugun nechta gilam
/// yuvildi" degan savol "bugun nechta m² yuvildi" dan ko'ra tushunarli.
/// Hajm har bir tur ichida o'z birligida jamlanadi - bitta turda ham
/// m², ham dona bo'lishi mumkin.
class ProductWork {
  const ProductWork({
    required this.productName,
    required this.itemCount,
    required this.volumes,
    required this.unmeasuredItems,
  });

  final String productName;

  /// Shu turdagi nechta xizmat bajarilgan.
  final int itemCount;

  /// Birlik bo'yicha jamlangan hajm.
  final List<WashVolume> volumes;

  /// Raqamli o'lchovi yo'q xizmatlar soni.
  final int unmeasuredItems;

  /// "148.5 m²" yoki "4 dona, 12 kg". Hajmi umuman bo'lmasa bo'sh.
  String get volumeLabel =>
      volumes.map((v) => formatVolume(v.quantity, v.unit)).join(', ');
}

/// Ish yozuvlarini xizmat turi bo'yicha jamlaydi.
///
/// Eng ko'p bajarilgan tur birinchi turadi - ro'yxat shu tartibda
/// o'qilishi qulay. Ishi bo'lmagan tur umuman qaytarilmaydi.
List<ProductWork> aggregateByProduct(List<WorkLogEntry> entries) {
  final byProduct = <String, List<WorkLogEntry>>{};
  for (final entry in entries) {
    final name = entry.item.productName.trim();
    byProduct.putIfAbsent(name.isEmpty ? 'Xizmat' : name, () => []).add(entry);
  }

  final result = <ProductWork>[];
  for (final group in byProduct.entries) {
    final stats = aggregateWorkLog(group.value);
    result.add(ProductWork(
      productName: group.key,
      itemCount: stats.totalItems,
      volumes: stats.volumes,
      unmeasuredItems: stats.unmeasuredItems,
    ));
  }

  result.sort((a, b) {
    final byCount = b.itemCount.compareTo(a.itemCount);
    return byCount != 0 ? byCount : a.productName.compareTo(b.productName);
  });
  return result;
}

/// Tanlangan davrda YUVILGAN xizmatlar hajmi - "Daromad va faollik"
/// bo'limidagi qisqa ko'rsatkich uchun.
WashStats washStatsForRange(
  List<Order> orders,
  DateTime start,
  DateTime end,
) =>
    aggregateWorkLog(
      workLogForRange(orders, start, end, stage: WorkStage.yuvildi),
    );

/// Tarix yozuvidan xizmatni topadi. Yangi yozuvlarda `itemKey` bor, eski
/// yozuvlarda esa faqat mahsulot nomi - shu sabab zaxira yo'l ham bor.
OrderItem? _resolveItem(
  Map<String, OrderItem> byKey,
  List<OrderItem> items,
  OrderHistoryEntry entry,
) {
  final key = entry.itemKey;
  if (key != null) return byKey[key];
  final name = entry.itemProductName;
  if (name == null) return null;
  for (final item in items) {
    if (item.productName == name) return item;
  }
  return null;
}

/// Raqamni birlik belgisi bilan chiroyli ko'rsatadi: "148.5 m²".
String formatVolume(double value, MeasureUnit unit) {
  final rounded = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$rounded ${unit.short}';
}
