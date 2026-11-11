import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import '../models/staff_access.dart';
import '../models/work_section.dart';
import 'driver_assignment.dart';
import 'order_sections.dart';

/// Qidiruvda xizmat qaysi bo'limga tegishli hisoblanadi.
///
/// Sexdagi xizmat - o'z bosqichining bo'limiga ([sectionOfItem]). Olib
/// kelinishi kerak bo'lgan buyurtmaning xizmatlari va mijozga topshirilgan
/// xizmatlar esa Yetgazma bo'liminiki. Bekor qilingan buyurtma hech
/// kimga ko'rsatilmaydi.
WorkSection? searchSectionOfItem(Order order, OrderItem item) {
  if (order.isCancelled) return null;
  if (order.status == OrderStatus.olibKelish) return WorkSection.yetgazma;
  if (item.isDelivered) return WorkSection.yetgazma;
  return sectionOfItem(item);
}

/// Xodim qidiruv natijasida ko'ra oladigan xizmatlar: faqat o'zi
/// vakolatli bo'limlarda turganlari. Boshqaruvchi hammasini ko'radi.
///
/// Yetgazma bo'limidagi xizmatlar oddiy dastavchiga faqat buyurtma
/// o'ziga biriktirilgan bo'lsa ko'rinadi ([canSeeTransportPart]).
List<OrderItem> itemsVisibleInSearch(
  Order order,
  StaffAccess access, {
  String userId = '',
}) {
  if (access.isAdmin) return order.items;
  final transport = canSeeTransportPart(order, access, userId);
  return order.items.where((item) {
    final section = searchSectionOfItem(order, item);
    if (section == WorkSection.yetgazma) return transport;
    return section != null && access.has(section);
  }).toList();
}

/// Buyurtma xodimga tegishlimi - mijoz ismi faqat shunda ko'rsatiladi.
///
/// Xizmati vakolatli bo'limda turgan, yoki (xizmati hali qo'shilmagan)
/// olib kelinadigan buyurtma xodimga biriktirilgan bo'lsa.
bool isOrderVisibleInSearch(
  Order order,
  StaffAccess access, {
  String userId = '',
}) {
  if (access.isAdmin) return true;
  if (order.isCancelled) return false;
  if (order.status == OrderStatus.olibKelish &&
      canSeeTransportPart(order, access, userId)) {
    return true;
  }
  return itemsVisibleInSearch(order, access, userId: userId).isNotEmpty;
}
