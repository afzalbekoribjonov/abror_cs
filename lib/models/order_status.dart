enum OrderStatus {
  olibKelish('olib_kelish', 'Olib kelish'),
  ishniBoshlash('ishni_boshlash', 'Ishni boshlash'),
  yuvishda('yuvishda', 'Yuvishda'),
  yetgazishgaTayyor('yetgazishga_tayyor', 'Yetgazishga tayyor'),

  /// Tayyor, lekin uzoq vaqt olib ketilmagan buyurtma. Kundalik
  /// ro'yxatlardan chiqariladi va faqat "Omborxona" bo'limida turadi
  /// (qarang: `warehouse.dart`). U yerdan odatdagidek topshiriladi.
  omborxona('omborxona', 'Omborxonada'),
  yetgazildi('yetgazildi', 'Yetgazildi'),

  /// Buyurtma bajarilmadi - sabab bilan bekor qilindi. Bazadan
  /// o'chirilmaydi, mijoz tarixida sababi bilan ko'rinib turadi.
  bekorQilindi('bekor_qilindi', 'Bekor qilindi');

  const OrderStatus(this.key, this.label);
  final String key;
  final String label;

  /// Ro'yxat kartasi uchun qisqa nom.
  ///
  /// Kartaning pastki qatorida telefon raqami, bosqich ikonkalari va
  /// holat belgisi yonma-yon turadi. Tor (360 dp) telefonda
  /// "Yetgazishga tayyor" kabi uzun nom raqamni siqib, uni o'qib
  /// bo'lmaydigan darajada kichraytirardi. To'liq nom buyurtma ichida.
  String get shortLabel {
    switch (this) {
      case OrderStatus.olibKelish:
        return 'Olib kelish';
      case OrderStatus.ishniBoshlash:
        return 'Navbatda';
      case OrderStatus.yuvishda:
        return 'Yuvishda';
      case OrderStatus.yetgazishgaTayyor:
        return 'Tayyor';
      case OrderStatus.omborxona:
        return 'Omborda';
      case OrderStatus.yetgazildi:
        return 'Yetgazildi';
      case OrderStatus.bekorQilindi:
        return 'Bekor';
    }
  }

  static OrderStatus fromKey(String key) {
    return OrderStatus.values.firstWhere(
      (s) => s.key == key,
      orElse: () => OrderStatus.olibKelish,
    );
  }

  /// Buyurtma sexga kirgan (qabul qilingan yoki o'zi kelgan) - Yuvish va
  /// Qadoqlash bo'limlari faqat shu holatdagi buyurtmalarni ko'rsatadi.
  /// `ishniBoshlash` faqat eski (migratsiyadan oldingi) ma'lumot uchun.
  bool get isInWorkshop =>
      this == OrderStatus.yuvishda || this == OrderStatus.ishniBoshlash;
}

enum DeliveryType {
  olibKelish('olib_kelish', 'Olib kelish'),
  oziKeldi('ozi_keldi', 'O\'zi keldi');

  const DeliveryType(this.key, this.label);
  final String key;
  final String label;

  static DeliveryType fromKey(String key) {
    return DeliveryType.values.firstWhere(
      (s) => s.key == key,
      orElse: () => DeliveryType.oziKeldi,
    );
  }
}
