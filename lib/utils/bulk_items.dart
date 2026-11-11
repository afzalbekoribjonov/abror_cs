import '../models/item_status.dart';
import '../models/order.dart';
import '../models/order_item.dart';

/// Ommaviy belgilashda tanlangan xizmatlar - buyurtmasi bilan.
typedef BulkGroup = ({Order order, List<OrderItem> items});

/// Tanlov kaliti: "buyurtma/xizmat".
String bulkKey(Order order, OrderItem item) => '${order.id}/${item.key}';

/// Yuvish bo'limida bir yo'la "Qadoqlashga" o'tkazsa bo'ladigan xizmat.
///
/// Shart buyurtma sahifasidagi "Qadoqlashga o'tkazish" tugmasi bilan bir
/// xil: yuvish bosqichida, o'lchangan va ishi boshlangan.
bool canBulkToPackaging(Order order, OrderItem item) {
  if (order.isCancelled || !order.status.isInWorkshop) return false;
  if (item.isDelivered || !item.isMeasured) return false;
  final washing = item.status == ItemStatus.yuvilmoqda ||
      item.status == ItemStatus.qaytaYuvildi;
  return washing && !item.canStartWash;
}

/// Qadoqlash bo'limida bir yo'la "Qadoqlandi" qilsa bo'ladigan xizmat.
bool canBulkToReady(Order order, OrderItem item) =>
    !order.isCancelled &&
    !item.isDelivered &&
    item.status == ItemStatus.qadoqlashda;

/// Shu ro'yxatdan tanlanganlari - faqat hali ham shartga mos keladiganlari
/// (ro'yxat jonli yangilanadi, boshqa xodim xizmatni o'tkazib yuborgan
/// bo'lishi mumkin).
List<BulkGroup> bulkSelection(
  List<Order> orders,
  Set<String> selected,
  bool Function(Order order, OrderItem item) eligible,
) {
  final result = <BulkGroup>[];
  for (final order in orders) {
    final items = [
      for (final item in order.items)
        if (eligible(order, item) && selected.contains(bulkKey(order, item)))
          item,
    ];
    if (items.isNotEmpty) result.add((order: order, items: items));
  }
  return result;
}
