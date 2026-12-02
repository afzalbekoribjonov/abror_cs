import '../utils/firebase_map.dart';
import '../utils/money.dart';
import 'comment.dart';
import 'order_payment.dart';
import 'item_status.dart';
import 'order_history_entry.dart';
import 'order_item.dart';
import 'order_status.dart';

class Order {
  const Order({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.address,
    required this.deadline,
    required this.deliveryType,
    required this.status,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    required this.items,
    required this.totalPrice,
    required this.comments,
    required this.history,
    this.pickedUpAt,
    this.arrivedAt,
    this.washStartedAt,
    this.readyAt,
    this.deliveredAt,
    this.paymentMethod,
    this.paymentAmount,
    this.debtAmount = 0,
    this.discountAmount = 0,
    this.payments = const [],
    this.hasStoredPayments = false,
    this.cancelledAt,
    this.cancelReason,
    this.cancelledByName,
    this.returnedAt,
    this.returnReason,
    this.returnedByName,
    this.returnCount = 0,
    this.pickupLat,
    this.pickupLng,
    this.warehouseAt,
    this.pickupDriverId = '',
    this.pickupDriverName = '',
    this.deliveryDriverId = '',
    this.deliveryDriverName = '',
  });

  factory Order.fromMap(String id, Map<dynamic, dynamic> map) {
    final items = <OrderItem>[];
    for (final entry in asFirebaseMap(map['items']).entries) {
      if (entry.value is! Map) continue;
      items.add(OrderItem.fromMap(entry.key, entry.value as Map));
    }
    items.sort(
      (a, b) => (int.tryParse(a.key) ?? 0).compareTo(int.tryParse(b.key) ?? 0),
    );

    final comments = <Comment>[];
    for (final entry in asFirebaseMap(map['comments']).entries) {
      if (entry.value is! Map) continue;
      comments.add(Comment.fromMap(entry.key, entry.value as Map));
    }
    comments.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // To'lovlar bitta ro'yxatda yig'iladi. Yangi yozuvlar `payments`
    // tugunida, eski buyurtmalarda esa `paymentAmount` (topshirishdagi
    // to'lov) va `debtPayments` (keyingi qarz to'lovlari) bo'lgan -
    // ular ham shu ro'yxatga qo'shiladi, aks holda eski buyurtmalarning
    // puli yo'qolib qolardi.
    final storedPayments = asFirebaseMap(map['payments']);
    final payments = <OrderPayment>[];
    for (final entry in storedPayments.entries) {
      if (entry.value is! Map) continue;
      payments.add(OrderPayment.fromMap(entry.key, entry.value as Map));
    }
    final hasStoredPayments = payments.isNotEmpty;

    if (!hasStoredPayments) {
      final legacyAmount = (map['paymentAmount'] as num?)?.toDouble() ?? 0;
      final deliveredAt = (map['deliveredAt'] as num?)?.toInt();
      if (legacyAmount > 0 && deliveredAt != null) {
        payments.add(OrderPayment(
          key: 'legacy',
          amount: legacyAmount,
          method: map['paymentMethod'] as String? ?? '',
          at: deliveredAt,
          byEmployeeId: '',
          byName: '',
          kind: PaymentKind.delivery,
        ));
      }
      for (final entry in asFirebaseMap(map['debtPayments']).entries) {
        if (entry.value is! Map) continue;
        final legacy = OrderPayment.fromMap(entry.key, entry.value as Map);
        payments.add(OrderPayment(
          key: 'legacyDebt-${legacy.key}',
          amount: legacy.amount,
          method: legacy.method,
          at: legacy.at,
          byEmployeeId: legacy.byEmployeeId,
          byName: legacy.byName,
          kind: PaymentKind.debt,
        ));
      }
    }
    payments.sort((a, b) => a.at.compareTo(b.at));

    final history = <OrderHistoryEntry>[];
    for (final entry in asFirebaseMap(map['history']).entries) {
      if (entry.value is! Map) continue;
      history.add(OrderHistoryEntry.fromMap(entry.key, entry.value as Map));
    }
    history.sort((a, b) => a.at.compareTo(b.at));

    return Order(
      id: int.tryParse(id) ?? 0,
      customerName: map['customerName'] as String? ?? '',
      customerPhone: map['customerPhone'] as String? ?? '',
      address: map['address'] as String? ?? '',
      deadline: (map['deadline'] as num?)?.toInt(),
      deliveryType: DeliveryType.fromKey(map['deliveryType'] as String? ?? ''),
      status: OrderStatus.fromKey(map['status'] as String? ?? ''),
      createdBy: map['createdBy'] as String? ?? '',
      createdByName: map['createdByName'] as String? ?? '',
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      items: items,
      totalPrice: (map['totalPrice'] as num?)?.toDouble() ?? 0,
      comments: comments,
      history: history,
      pickedUpAt: (map['pickedUpAt'] as num?)?.toInt(),
      arrivedAt: (map['arrivedAt'] as num?)?.toInt(),
      washStartedAt: (map['washStartedAt'] as num?)?.toInt(),
      readyAt: (map['readyAt'] as num?)?.toInt(),
      deliveredAt: (map['deliveredAt'] as num?)?.toInt(),
      paymentMethod: map['paymentMethod'] as String?,
      paymentAmount: (map['paymentAmount'] as num?)?.toDouble(),
      debtAmount: (map['debtAmount'] as num?)?.toDouble() ?? 0,
      discountAmount: (map['discountAmount'] as num?)?.toDouble() ?? 0,
      payments: payments,
      hasStoredPayments: hasStoredPayments,
      cancelledAt: (map['cancelledAt'] as num?)?.toInt(),
      cancelReason: map['cancelReason'] as String?,
      cancelledByName: map['cancelledByName'] as String?,
      returnedAt: (map['returnedAt'] as num?)?.toInt(),
      returnReason: map['returnReason'] as String?,
      returnedByName: map['returnedByName'] as String?,
      returnCount: (map['returnCount'] as num?)?.toInt() ?? 0,
      pickupLat: (map['pickupLat'] as num?)?.toDouble(),
      pickupLng: (map['pickupLng'] as num?)?.toDouble(),
      warehouseAt: (map['warehouseAt'] as num?)?.toInt(),
      pickupDriverId: map['pickupDriverId'] as String? ?? '',
      pickupDriverName: map['pickupDriverName'] as String? ?? '',
      deliveryDriverId: map['deliveryDriverId'] as String? ?? '',
      deliveryDriverName: map['deliveryDriverName'] as String? ?? '',
    );
  }

  final int id;
  final String customerName;
  final String customerPhone;
  final String address;

  /// Mijozga topshirish uchun kelishilgan so'nggi sana (millisecondsSinceEpoch).
  /// Ixtiyoriy - kiritilmasligi mumkin.
  final int? deadline;
  final DeliveryType deliveryType;
  final OrderStatus status;
  final String createdBy;
  final String createdByName;
  final int createdAt;
  final List<OrderItem> items;
  final double totalPrice;
  final List<Comment> comments;
  final List<OrderHistoryEntry> history;
  final int? pickedUpAt;

  /// Buyurtma sexga kelgan payt (o'zi kelgan mijozda - yaratilganda,
  /// olib kelinganida - qabul qilinganda). Eski yozuvlarda bo'lmaydi -
  /// u holda tarixdan aniqlanadi (qarang: `workshopArrivalOf`).
  final int? arrivedAt;
  final int? washStartedAt;
  final int? readyAt;
  final int? deliveredAt;

  /// Yetgazib berilganda to'lov usuli ("naqd" | "karta") va olingan summa.
  final String? paymentMethod;
  final double? paymentAmount;

  /// To'liq olinmagan summaning taqsimoti. Dastavchik topshirish paytida
  /// farqni aynan qaysi biri ekanini o'zi belgilaydi:
  ///  * [debtAmount]     - mijoz keyin to'laydi (Qarzdorlarga tushadi)
  ///  * [discountAmount] - kechirildi, hech qachon olinmaydi
  final double debtAmount;
  final double discountAmount;

  /// Buyurtma bo'yicha qabul qilingan barcha to'lovlar - oldindan,
  /// topshirishda va keyingi qarz to'lovlari birgalikda. Eng eskisi
  /// birinchi.
  final List<OrderPayment> payments;

  /// To'lovlar `payments` tugunidan o'qildimi. false bo'lsa ular eski
  /// maydonlardan tiklangan - yangi to'lov qo'shilganda ular avval
  /// ko'chirib yoziladi (qarang: OrderService.addPayment).
  final bool hasStoredPayments;

  /// Bekor qilingan buyurtma: bazada qoladi, lekin ish jarayonidan
  /// chiqariladi. Sabab majburiy yoziladi.
  final int? cancelledAt;
  final String? cancelReason;
  final String? cancelledByName;

  /// Mijoz sifatdan norozi bo'lib qaytargan buyurtma.
  ///
  /// Buyurtma bekor qilinmaydi va pul qaytarilmaydi - u shunchaki
  /// sexga qaytib, qaytadan yuviladi. Shu sabab olingan pul ham,
  /// buyurtma raqami ham o'z joyida qoladi.
  final int? returnedAt;
  final String? returnReason;
  final String? returnedByName;

  /// Necha marta qaytarilgan - sifat nazorati uchun.
  final int returnCount;

  bool get isCancelled => status == OrderStatus.bekorQilindi;

  /// Hech bo'lmasa bir marta qaytarilganmi.
  bool get wasReturned => returnCount > 0;

  /// Qaytarilgan va hali sexga olib kelinmagan - "Olib kelish"
  /// ro'yxatida qizil belgi bilan turadi.
  bool get isReturnPickup =>
      status == OrderStatus.olibKelish && returnedAt != null;

  /// Yopilmagan qarz bormi. Bir so'mdan kam kasr qoldig'i qarz emas -
  /// qarzdorlar so'rovi ham aynan shu chegarada ishlaydi.
  bool get hasDebt => hasMoney(debtAmount);

  /// Buyurtma bo'yicha umuman qabul qilingan pul.
  ///
  /// Barcha pul qiymatlari butun so'mga keltiriladi (qarang: [som]) -
  /// shunda ekrandagi raqam bilan hisobdagi raqam doim bir xil.
  double get totalReceived =>
      som(payments.fold<double>(0, (sum, p) => sum + p.amount));

  /// Mijoz to'lashi kerak bo'lgan summa - chegirma ayirilgandan keyin.
  double get payableTotal {
    final value = som(totalPrice) - som(discountAmount);
    return value < 0 ? 0 : value;
  }

  /// Hali to'lanmagan qoldiq.
  double get remainingAmount {
    final value = payableTotal - totalReceived;
    return value < 0 ? 0 : value;
  }

  /// Mijoz ortiqcha to'lagan bo'lsa - qaytariladigan summa.
  double get overpaidAmount {
    final value = totalReceived - payableTotal;
    return value < 0 ? 0 : value;
  }

  /// Oldindan (topshirishdan oldin) to'langan pul bormi.
  bool get hasPayments => payments.isNotEmpty;

  /// Dastavchik "Olib kelish" bosqichida saqlagan manzil koordinatalari -
  /// "Yo'lga chiqish" tugmasi shu orqali xaritani ochadi.
  final double? pickupLat;
  final double? pickupLng;

  bool get hasPickupLocation => pickupLat != null && pickupLng != null;

  /// Omborxonaga o'tkazilgan vaqt.
  final int? warehouseAt;

  /// Mijozdan olib kelishga biriktirilgan dastavchi (Nazorat bo'limi
  /// biriktiradi). Bo'sh bo'lsa - hali biriktirilmagan.
  final String pickupDriverId;
  final String pickupDriverName;

  /// Mijozga yetkazishga biriktirilgan dastavchi. Olib kelgan dastavchi
  /// bilan bir xil bo'lishi shart emas.
  final String deliveryDriverId;
  final String deliveryDriverName;

  bool get isInWarehouse => status == OrderStatus.omborxona;

  /// Topshirishga tayyor (oddiy yoki omborxonadan) - "Yetgazildi" tugmasi
  /// shu holatlarda chiqadi.
  bool get isReadyToHandOver =>
      status == OrderStatus.yetgazishgaTayyor || isInWarehouse;

  String get code => '#$id';

  /// Ishlov jarayonidagi (sexga tushgan) mahsulotlar orasida "Tayyor"
  /// bo'lganlar nisbati - buyurtma cardida progress sifatida ko'rsatiladi.
  int get readyItemCount =>
      items.where((i) => i.status == ItemStatus.tayyor).length;

  bool get allItemsReady =>
      items.isNotEmpty && items.every((i) => i.status == ItemStatus.tayyor);

  /// Hozir mijozga topshirib bo'ladigan xizmatlar: tayyor, lekin hali
  /// topshirilmagan. Buyurtma bo'lib topshirilganda shular beriladi.
  List<OrderItem> get deliverableItems => items
      .where((i) => i.status == ItemStatus.tayyor && !i.isDelivered)
      .toList();

  /// Hali topshirilmagan barcha xizmatlar (tayyor bo'lmaganlari ham).
  List<OrderItem> get undeliveredItems =>
      items.where((i) => !i.isDelivered).toList();

  int get deliveredItemCount => items.where((i) => i.isDelivered).length;

  /// Bir qismi topshirilgan, lekin hammasi emas.
  bool get isPartlyDelivered =>
      deliveredItemCount > 0 && deliveredItemCount < items.length;

  /// Sexda: kamida bitta xizmat tayyor, lekin buyurtma hali to'liq
  /// tayyor emas - "Deyarli tayyor" ro'yxati shundan tuziladi.
  bool get isPartlyReady => status.isInWorkshop && deliverableItems.isNotEmpty;
}
