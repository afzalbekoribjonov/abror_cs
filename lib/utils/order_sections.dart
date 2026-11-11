import '../models/item_status.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import '../models/work_section.dart';

/// Xizmat hozir qaysi bo'limda turibdi.
///
/// Topshirilgan xizmat hech bir bo'limda emas - u ish jarayonidan
/// butunlay chiqqan.
WorkSection? sectionOfItem(OrderItem item) {
  if (item.isDelivered) return null;
  switch (item.status) {
    case ItemStatus.yuvilmoqda:
    case ItemStatus.qaytaYuvildi:
      return WorkSection.yuvish;
    case ItemStatus.qadoqlashda:
      return WorkSection.qadoqlash;
    case ItemStatus.tayyor:
      return WorkSection.yetgazma;
  }
}

/// Boshqa bo'limda turgan xizmatlar haqida qisqa ma'lumot.
class ElsewhereItems {
  const ElsewhereItems(this.section, this.count);

  final WorkSection section;
  final int count;

  /// "2 ta xizmat qadoqlash bo'limida"
  String get label {
    switch (section) {
      case WorkSection.yuvish:
        return '$count ta xizmat yuvish bo\'limida';
      case WorkSection.qadoqlash:
        return '$count ta xizmat qadoqlash bo\'limida';
      case WorkSection.yetgazma:
        return '$count ta xizmat yetgazishga tayyor';
      case WorkSection.yangi:
      case WorkSection.nazorat:
        return '$count ta xizmat';
    }
  }
}

/// Buyurtma xizmatlarining bo'limlar bo'yicha taqsimoti.
///
/// Har bir bo'lim faqat o'zi ishlaydigan xizmatlarni ko'radi - shunda
/// yuvuvchi qadoqlashdagi mahsulotni, qadoqlovchi esa hali yuvilayotganini
/// izlab chalkashmaydi. Qolganlari soni bilan qisqa eslatmada turadi.
class SectionItems {
  const SectionItems({
    required this.current,
    required this.elsewhere,
    required this.delivered,
    required this.filtered,
  });

  /// Shu bo'limda ishlanadigan xizmatlar.
  final List<OrderItem> current;

  /// Boshqa bo'limlarda turganlari - bo'lim va soni bilan.
  final List<ElsewhereItems> elsewhere;

  /// Allaqachon mijozga topshirilganlari.
  final List<OrderItem> delivered;

  /// Ro'yxat haqiqatda filtrlandimi (bo'lim berilgan va ajratish
  /// ma'noli bo'lgan holat).
  final bool filtered;

  bool get hasElsewhere => elsewhere.isNotEmpty;

  /// "2 ta xizmat qadoqlash bo'limida · 1 ta xizmat yuvish bo'limida"
  String get elsewhereLabel => elsewhere.map((e) => e.label).join('  ·  ');

  /// Bo'lim bo'yicha eslatma + topshirilganlar soni.
  String get noteLabel {
    final parts = [
      ...elsewhere.map((e) => e.label),
      if (delivered.isNotEmpty) '${delivered.length} tasi topshirilgan',
    ];
    return parts.join('  ·  ');
  }

  bool get hasNote => elsewhere.isNotEmpty || delivered.isNotEmpty;
}

/// Buyurtma xizmatlarini bo'limga qarab ajratadi.
///
/// [section] null bo'lsa (mijoz tarixi, qidiruv, boshqaruv paneli)
/// hech narsa yashirilmaydi - u yerda to'liq ko'rinish kerak. Nazorat
/// ham buyurtmani to'liq ko'radi - u biror bosqichda ishlamaydi.
///
/// "Olib kelish" bosqichidagi buyurtmada ham ajratish qilinmaydi:
/// mahsulotlar hali sexga kirmagan, dastavchik esa ularning hammasini
/// olib kelishi kerak.
SectionItems splitItemsForSection(Order order, WorkSection? section) {
  final delivered = order.items.where((i) => i.isDelivered).toList();

  final noFilter = section == null ||
      section == WorkSection.yangi ||
      section == WorkSection.nazorat ||
      order.status == OrderStatus.yetgazildi ||
      order.isCancelled;

  if (noFilter) {
    return SectionItems(
      current: order.items,
      elsewhere: const [],
      delivered: const [],
      filtered: false,
    );
  }

  // "Olib kelish" bosqichi: mahsulotlar hali sexga kirmagan, shu sabab
  // bosqich bo'yicha ajratishning ma'nosi yo'q - dastavchik olib
  // keladigan hamma narsani ko'radi.
  //
  // Qaytarilgan buyurtmada esa faqat QAYTAYOTGAN xizmatlar ko'rinadi:
  // qolganlari mijozda qolgan, ularni qaytadan olib kelmaydi.
  if (order.status == OrderStatus.olibKelish) {
    return SectionItems(
      current: order.items.where((i) => !i.isDelivered).toList(),
      elsewhere: const [],
      delivered: delivered,
      filtered: true,
    );
  }

  final current = <OrderItem>[];
  final counts = <WorkSection, int>{};
  for (final item in order.items) {
    if (item.isDelivered) continue;
    final itemSection = sectionOfItem(item);
    if (itemSection == section) {
      current.add(item);
    } else if (itemSection != null) {
      counts[itemSection] = (counts[itemSection] ?? 0) + 1;
    }
  }

  // Eslatmada bo'limlar doim bir xil tartibda chiqadi.
  const order0 = [
    WorkSection.yuvish,
    WorkSection.qadoqlash,
    WorkSection.yetgazma,
  ];

  return SectionItems(
    current: current,
    elsewhere: [
      for (final s in order0)
        if ((counts[s] ?? 0) > 0) ElsewhereItems(s, counts[s]!),
    ],
    delivered: delivered,
    filtered: true,
  );
}
