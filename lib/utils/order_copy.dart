import '../models/order.dart';
import 'number_format.dart';

/// O'lchamning qisqa ko'rinishi - nusxa matnida qavs ichida turadi.
///
/// Saqlangan hajm matni odam o'qishi uchun to'liq yoziladi
/// ("3.1×2.6 m (8.06 m²)"), nusxada esa qisqasi kerak: "3.1x2.6".
String shortSizeLabel(String hajm) {
  final text = hajm.trim();
  if (text.isEmpty) return '';

  final area = RegExp(r'^([\d.]+)\s*×\s*([\d.]+)').firstMatch(text);
  if (area != null) return '${area.group(1)}x${area.group(2)}';

  final lower = text.toLowerCase();
  if (lower == 'katta' || lower == 'kichik') return lower;
  return text;
}

/// Buyurtmani mijozga yuborish uchun tayyor matn.
///
/// Uch holat bor:
///  * xizmat umuman qo'shilmagan - shunday deb yoziladi;
///  * xizmat bor, lekin biror biri hali o'lchanmagan - faqat nomlari
///    ko'rinadi va jami summa yozilmaydi (chunki u hali haqiqiy emas);
///  * hammasi o'lchangan - har bir qatorda narxi va oxirida jami.
///
/// [title] - birinchi qatorda raqamdan keyin turadigan nom (filialning
/// chek sarlavhasi). Bo'sh bo'lsa faqat raqam yoziladi.
String orderClipboardText(Order order, {String title = ''}) {
  final name = title.trim();
  final lines = <String>[name.isEmpty ? order.code : '${order.code} $name'];

  if (order.items.isEmpty) {
    lines.add('Hozircha xizmat qo\'shilmadi');
    return lines.join('\n');
  }

  var allPriced = true;
  for (final item in order.items) {
    final priced = item.isMeasured && item.price > 0;
    if (!priced) allPriced = false;

    final size = shortSizeLabel(item.hajm);
    final name =
        size.isEmpty ? item.productName : '${item.productName} ($size)';
    final id = item.itemId.isEmpty ? order.code : item.itemId;

    lines.add(priced ? '$id $name - ${formatAmount(item.price)}' : '$id $name');
  }

  if (allPriced) lines.add('Jami: ${formatAmount(order.totalPrice)}');
  return lines.join('\n');
}
