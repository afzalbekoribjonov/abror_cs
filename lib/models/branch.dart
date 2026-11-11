/// Filial - bitta ishxonaning boshqa hududdagi qismi.
///
/// Har bir filialning buyurtmalari, xodimlari, xizmat narxlari,
/// chiqimlari va kassasi bazada alohida tugunda turadi
/// (`b/<filial id>/...`). Shu sabab bir filialni ko'rish uchun faqat
/// o'sha filialning ma'lumoti yuklanadi.
class Branch {
  const Branch({
    required this.id,
    required this.name,
    this.createdAt = 0,
    this.paused = false,
  });

  factory Branch.fromMap(String id, Map<dynamic, dynamic> map) => Branch(
        id: id,
        name: (map['name'] as String? ?? '').trim(),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
        paused: map['paused'] == true,
      );

  /// Faqat [slots] dan biri: `b1`, `b2`, `b3`. Bazaning qoidalari ham
  /// aynan shu kalitlarni qabul qiladi - limit server tomonida ham
  /// ta'minlanadi.
  final String id;
  final String name;
  final int createdAt;

  /// Faoliyati vaqtincha to'xtatilgan: xodimlari tizimga kira olmaydi
  /// (baza qoidalari ham ularga filialni yopadi), ma'lumotlari esa
  /// saqlanib turadi. Boshqaruvchi uni istalgan payt qayta tiklaydi.
  final bool paused;

  /// Ko'rsatiladigan nom - nomi kiritilmagan bo'lsa tartib raqami.
  String get displayName =>
      name.isEmpty ? 'Filial ${slots.indexOf(id) + 1}' : name;

  /// Filiallar uchun ruxsat etilgan kalitlar. Ularning soni - limit.
  static const slots = ['b1', 'b2', 'b3'];

  static int get limit => slots.length;

  /// Yangi filial uchun birinchi bo'sh kalit. Hammasi band bo'lsa null.
  static String? freeSlot(Iterable<Branch> existing) {
    final taken = existing.map((b) => b.id).toSet();
    for (final slot in slots) {
      if (!taken.contains(slot)) return slot;
    }
    return null;
  }

  /// Filiallar doim bir xil tartibda: kalit bo'yicha (b1, b2, b3).
  static int compare(Branch a, Branch b) =>
      slots.indexOf(a.id).compareTo(slots.indexOf(b.id));

  @override
  bool operator ==(Object other) =>
      other is Branch &&
      other.id == id &&
      other.name == name &&
      other.paused == paused;

  @override
  int get hashCode => Object.hash(id, name, paused);
}
