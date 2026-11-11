/// Chek sarlavhasi qanday chop etilishi.
enum ReceiptHeader {
  text('Matn', 'Nom va qo\'shimcha qatorlar'),
  none('Yo\'q', 'Sarlavhasiz boshlanadi');

  const ReceiptHeader(this.label, this.hint);

  final String label;
  final String hint;

  static ReceiptHeader fromName(String? name) {
    for (final value in ReceiptHeader.values) {
      if (value.name == name) return value;
    }
    return ReceiptHeader.text;
  }
}

/// Qatorning qog'ozdagi joylashuvi.
enum ReceiptAlign {
  left('Chapda'),
  center('O\'rtada'),
  right('O\'ngda');

  const ReceiptAlign(this.label);

  final String label;

  static ReceiptAlign fromName(String? name, ReceiptAlign fallback) {
    for (final value in ReceiptAlign.values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

/// Qator harflarining kattaligi.
///
/// Termoprinter harfni faqat butun songa ko'paytira oladi, shu sabab uch
/// xil o'lcham bor. Eni ikki barobar bo'lsa qatorga ikki barobar kam
/// belgi sig'adi - matn shunga qarab tayyorlanadi.
enum ReceiptTextScale {
  normal('Oddiy', 1, 1),
  tall('Baland', 1, 2),
  large('Katta', 2, 2);

  const ReceiptTextScale(this.label, this.widthScale, this.heightScale);

  final String label;

  /// Bitta belgi necha barobar keng chiqadi (1 yoki 2).
  final int widthScale;

  /// Bitta belgi necha barobar baland chiqadi (1 yoki 2).
  final int heightScale;

  static ReceiptTextScale fromName(String? name, ReceiptTextScale fallback) {
    for (final value in ReceiptTextScale.values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

/// Chek ko'rinishi.
///
/// Har bir filial uchun alohida saqlanadi: shu filialning barcha
/// telefonlarida chek bir xil chiqadi.
class ReceiptSettings {
  const ReceiptSettings({
    this.header = ReceiptHeader.text,
    this.titleText = '',
    this.headerNote = '',
    this.headerAlign = ReceiptAlign.center,
    this.showOrderNumber = true,
    this.showOrderDate = true,
    this.showCustomerName = false,
    this.showCustomerPhone = false,
    this.numberItems = true,
    this.showItemSizes = true,
    this.showItemPrices = true,
    this.spaceBetweenItems = true,
    this.showTotal = true,
    this.showDebt = true,
    this.showDiscount = true,
    this.showPaid = true,
    this.totalLabel = 'Jami:',
    this.debtLabel = 'Qarzdorlik:',
    this.remainingLabel = 'Qoldiq:',
    this.discountLabel = 'Chegirma:',
    this.paidLabel = 'To\'langan:',
    this.paidScale = ReceiptTextScale.tall,
    this.showCurrency = true,
    this.footerText = 'E\'tiboringiz uchun rahmat!',
    this.footerAlign = ReceiptAlign.center,
    this.feedLines = 2,
  });

  final ReceiptHeader header;

  /// [ReceiptHeader.text] tanlanganda qalin harf bilan chop etiladigan
  /// nom. Bo'sh bo'lsa chiqmaydi.
  final String titleText;

  /// Nomdan keyingi qo'shimcha qatorlar - manzil, telefon va h.k. Har
  /// bir qator alohida chop etiladi. Bo'sh bo'lsa chiqmaydi.
  final String headerNote;

  /// Sarlavha, buyurtma raqami va mijoz qatorlari joylashuvi.
  final ReceiptAlign headerAlign;

  /// "#395" - buyurtma raqami.
  final bool showOrderNumber;

  /// Topshirilgan sana va vaqt.
  final bool showOrderDate;

  final bool showCustomerName;
  final bool showCustomerPhone;

  /// Xizmatlar oldidagi tartib raqami ("1. Gilam").
  final bool numberItems;

  /// Xizmat yonidagi o'lcham ("3.45x4.80").
  final bool showItemSizes;

  /// Har bir xizmatning narxi.
  final bool showItemPrices;

  /// Xizmatlar orasida bo'sh qator.
  final bool spaceBetweenItems;

  final bool showTotal;
  final bool showDebt;
  final bool showDiscount;
  final bool showPaid;

  final String totalLabel;

  /// Topshirilgan buyurtmadagi yopilmagan summa - bu haqiqiy qarz.
  final String debtLabel;

  /// Hali topshirilmagan buyurtmadagi yopilmagan summa. U qarz emas:
  /// pul topshirishda olinadi, shu sabab nomi ham boshqacha.
  final String remainingLabel;

  final String discountLabel;
  final String paidLabel;

  /// "To'langan" qatori qanchalik katta chiqishi.
  ///
  /// Standart holat - [ReceiptTextScale.tall]: harflar ikki barobar
  /// baland, lekin eni o'zgarmagani uchun nom va summa bitta qatorda
  /// qoladi. [ReceiptTextScale.large] da qatorga ikki barobar kam belgi
  /// sig'adi, shu sabab summa pastki qatorga tushadi.
  final ReceiptTextScale paidScale;

  /// Summalardan keyin "so'm" yozilsinmi.
  final bool showCurrency;

  /// Chek oxiridagi matn - bo'sh bo'lsa chop etilmaydi.
  final String footerText;
  final ReceiptAlign footerAlign;

  /// Qog'ozni yirtib olish uchun oxirida qoldiriladigan bo'sh qatorlar.
  final int feedLines;

  /// Sarlavha nomi - sarlavha o'chirilgan yoki nom bo'sh bo'lsa null.
  String? get title {
    if (header == ReceiptHeader.none) return null;
    final value = titleText.trim();
    return value.isEmpty ? null : value;
  }

  /// Nom ostidagi qo'shimcha qatorlar - bo'shlari tashlanadi.
  List<String> get noteLines {
    if (header == ReceiptHeader.none) return const [];
    return headerNote
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  ReceiptSettings copyWith({
    ReceiptHeader? header,
    String? titleText,
    String? headerNote,
    ReceiptAlign? headerAlign,
    bool? showOrderNumber,
    bool? showOrderDate,
    bool? showCustomerName,
    bool? showCustomerPhone,
    bool? numberItems,
    bool? showItemSizes,
    bool? showItemPrices,
    bool? spaceBetweenItems,
    bool? showTotal,
    bool? showDebt,
    bool? showDiscount,
    bool? showPaid,
    String? totalLabel,
    String? debtLabel,
    String? remainingLabel,
    String? discountLabel,
    String? paidLabel,
    ReceiptTextScale? paidScale,
    bool? showCurrency,
    String? footerText,
    ReceiptAlign? footerAlign,
    int? feedLines,
  }) {
    return ReceiptSettings(
      header: header ?? this.header,
      titleText: titleText ?? this.titleText,
      headerNote: headerNote ?? this.headerNote,
      headerAlign: headerAlign ?? this.headerAlign,
      showOrderNumber: showOrderNumber ?? this.showOrderNumber,
      showOrderDate: showOrderDate ?? this.showOrderDate,
      showCustomerName: showCustomerName ?? this.showCustomerName,
      showCustomerPhone: showCustomerPhone ?? this.showCustomerPhone,
      numberItems: numberItems ?? this.numberItems,
      showItemSizes: showItemSizes ?? this.showItemSizes,
      showItemPrices: showItemPrices ?? this.showItemPrices,
      spaceBetweenItems: spaceBetweenItems ?? this.spaceBetweenItems,
      showTotal: showTotal ?? this.showTotal,
      showDebt: showDebt ?? this.showDebt,
      showDiscount: showDiscount ?? this.showDiscount,
      showPaid: showPaid ?? this.showPaid,
      totalLabel: totalLabel ?? this.totalLabel,
      debtLabel: debtLabel ?? this.debtLabel,
      remainingLabel: remainingLabel ?? this.remainingLabel,
      discountLabel: discountLabel ?? this.discountLabel,
      paidLabel: paidLabel ?? this.paidLabel,
      paidScale: paidScale ?? this.paidScale,
      showCurrency: showCurrency ?? this.showCurrency,
      footerText: footerText ?? this.footerText,
      footerAlign: footerAlign ?? this.footerAlign,
      feedLines: feedLines ?? this.feedLines,
    );
  }

  Map<String, Object?> toMap() => {
        'header': header.name,
        'titleText': titleText,
        'headerNote': headerNote,
        'headerAlign': headerAlign.name,
        'showOrderNumber': showOrderNumber,
        'showOrderDate': showOrderDate,
        'showCustomerName': showCustomerName,
        'showCustomerPhone': showCustomerPhone,
        'numberItems': numberItems,
        'showItemSizes': showItemSizes,
        'showItemPrices': showItemPrices,
        'spaceBetweenItems': spaceBetweenItems,
        'showTotal': showTotal,
        'showDebt': showDebt,
        'showDiscount': showDiscount,
        'showPaid': showPaid,
        'totalLabel': totalLabel,
        'debtLabel': debtLabel,
        'remainingLabel': remainingLabel,
        'discountLabel': discountLabel,
        'paidLabel': paidLabel,
        'paidScale': paidScale.name,
        'showCurrency': showCurrency,
        'footerText': footerText,
        'footerAlign': footerAlign.name,
        'feedLines': feedLines,
      };

  factory ReceiptSettings.fromMap(Map<dynamic, dynamic> map) {
    const fallback = ReceiptSettings();
    bool flag(String key, bool or) => map[key] as bool? ?? or;
    String text(String key, String or) => map[key] as String? ?? or;

    return ReceiptSettings(
      header: ReceiptHeader.fromName(map['header'] as String?),
      titleText: text('titleText', fallback.titleText),
      headerNote: text('headerNote', fallback.headerNote),
      headerAlign: ReceiptAlign.fromName(
          map['headerAlign'] as String?, fallback.headerAlign),
      showOrderNumber: flag('showOrderNumber', fallback.showOrderNumber),
      showOrderDate: flag('showOrderDate', fallback.showOrderDate),
      showCustomerName: flag('showCustomerName', fallback.showCustomerName),
      showCustomerPhone: flag('showCustomerPhone', fallback.showCustomerPhone),
      numberItems: flag('numberItems', fallback.numberItems),
      showItemSizes: flag('showItemSizes', fallback.showItemSizes),
      showItemPrices: flag('showItemPrices', fallback.showItemPrices),
      spaceBetweenItems: flag('spaceBetweenItems', fallback.spaceBetweenItems),
      showTotal: flag('showTotal', fallback.showTotal),
      showDebt: flag('showDebt', fallback.showDebt),
      showDiscount: flag('showDiscount', fallback.showDiscount),
      showPaid: flag('showPaid', fallback.showPaid),
      totalLabel: text('totalLabel', fallback.totalLabel),
      debtLabel: text('debtLabel', fallback.debtLabel),
      remainingLabel: text('remainingLabel', fallback.remainingLabel),
      discountLabel: text('discountLabel', fallback.discountLabel),
      paidLabel: text('paidLabel', fallback.paidLabel),
      paidScale: ReceiptTextScale.fromName(
          map['paidScale'] as String?, fallback.paidScale),
      showCurrency: flag('showCurrency', fallback.showCurrency),
      footerText: text('footerText', fallback.footerText),
      footerAlign: ReceiptAlign.fromName(
          map['footerAlign'] as String?, fallback.footerAlign),
      feedLines: (map['feedLines'] as num?)?.toInt().clamp(0, 10) ??
          fallback.feedLines,
    );
  }
}
