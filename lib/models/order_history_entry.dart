class OrderHistoryEntry {
  const OrderHistoryEntry({
    required this.key,
    required this.type,
    required this.byEmployeeId,
    required this.byName,
    required this.at,
    this.fromStatus,
    this.toStatus,
    this.note,
    this.itemProductName,
    this.itemKey,
  });

  factory OrderHistoryEntry.fromMap(String key, Map<dynamic, dynamic> map) {
    return OrderHistoryEntry(
      key: key,
      type: map['type'] as String? ?? '',
      byEmployeeId: map['byEmployeeId'] as String? ?? '',
      byName: map['byName'] as String? ?? '',
      at: (map['at'] as num?)?.toInt() ?? 0,
      fromStatus: map['fromStatus'] as String?,
      toStatus: map['toStatus'] as String?,
      note: map['note'] as String?,
      itemProductName: map['itemProductName'] as String?,
      itemKey: map['itemKey'] as String?,
    );
  }

  final String key;
  final String type;
  final String byEmployeeId;
  final String byName;
  final int at;

  /// "status_changed"/"order_created" uchun OrderStatus kaliti, lekin
  /// "item_status_changed" uchun ItemStatus kaliti.
  final String? fromStatus;
  final String? toStatus;

  /// Erkin matn izoh - masalan qayta yuvish sababi yoki to'lov tafsiloti.
  final String? note;

  /// Faqat xizmatga tegishli yozuvlar uchun - qaysi xizmat ekanini
  /// ko'rsatish uchun.
  final String? itemProductName;

  /// Xizmatning `items` map'idagi kaliti. Shu orqali bitta xizmatning
  /// o'z tarixini aniq ajratib olish mumkin. Eski yozuvlarda bo'lmaydi -
  /// ular nom bo'yicha taxminan solishtiriladi.
  final String? itemKey;

  /// Shu tarix yozuvi berilgan xizmatga tegishlimi.
  bool belongsToItem(String key, String productName) {
    if (itemKey != null) return itemKey == key;
    // Eski (itemKey yozilmagan) yozuvlar uchun - nom bo'yicha.
    return itemProductName != null && itemProductName == productName;
  }

  Map<String, Object?> toMap() => {
        'type': type,
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': at,
        if (fromStatus != null) 'fromStatus': fromStatus,
        if (toStatus != null) 'toStatus': toStatus,
        if (note != null) 'note': note,
        if (itemProductName != null) 'itemProductName': itemProductName,
        if (itemKey != null) 'itemKey': itemKey,
      };
}
