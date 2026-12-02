import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/finance.dart' show KassaLogType;
import '../models/item_status.dart';
import '../models/measure_unit.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_payment.dart';
import '../models/order_status.dart';
import '../models/product.dart';
import '../utils/bulk_items.dart';
import '../utils/date_utils.dart';
import '../utils/delivery_stats.dart' show cashPaymentLabel;
import '../utils/driver_assignment.dart';
import '../utils/firebase_map.dart';
import '../utils/number_format.dart';
import '../utils/money.dart';
import '../utils/offline_write.dart';
import '../utils/payment_math.dart';
import '../utils/phone.dart';
import 'cash_service.dart';
import 'db_paths.dart';
import 'finance_service.dart';
import 'orders_cache.dart';
import 'workspace.dart';

/// Hisoblash bosqichida tayyorlangan, alohida jismoniy birlikka aylantirilgan
/// mahsulot — hali Firebase'ga yozilmagan, faqat qurilmada.
class NewOrderItemDraft {
  const NewOrderItemDraft({
    required this.productId,
    required this.productName,
    required this.hajm,
    required this.price,
    this.unit,
    this.quantity = 0,
    this.custom,
  });

  final String productId;
  final String productName;
  final String hajm;
  final double price;

  /// Statistika uchun raqamli o'lchov - o'lchanmagan xizmatda null/0.
  final MeasureUnit? unit;
  final double quantity;

  /// Qo'lda kiritilgan xizmat bo'lsa - uning narx ma'lumoti.
  final Product? custom;

  Map<String, Object?> toFirebase({
    required String itemId,
    required String createdBy,
  }) =>
      {
        'itemId': itemId,
        'productId': productId,
        'productName': productName,
        'hajm': hajm,
        'price': price,
        'createdBy': createdBy,
        'status': ItemStatus.yuvilmoqda.key,
        if (unit != null) 'unit': unit!.key,
        if (quantity > 0) 'quantity': quantity,
        if (custom != null) 'custom': custom!.toPricingMap(),
      };
}

/// Joriy filialning buyurtmalari.
///
/// Har bir filialning buyurtmalari o'z tugunida (`b/<filial>/orders`) va
/// raqamlari ham alohida hisoblanadi.
class OrderService {
  OrderService({FirebaseDatabase? database, String? branchId})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId;

  final FirebaseDatabase _db;
  final String _branchId;

  String get _branchPath => DbPaths.branch(_branchId);
  String get _ordersPath => '$_branchPath/orders';

  /// Bitta buyurtmani jonli kuzatadi - to'liq ko'rinish (OrderDetailScreen)
  /// shu orqali doim eng so'nggi ma'lumotni ko'rsatadi, statik nusxa bilan
  /// ishlash oqibatida kelib chiqadigan "eskirgan holat" muammosi bo'lmaydi.
  Stream<Order?> streamOrder(int orderId) {
    return _db.ref('$_ordersPath/$orderId').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return null;
      try {
        return Order.fromMap('$orderId', raw);
      } catch (e, st) {
        debugPrint('Buyurtmani o\'qib bo\'lmadi ($orderId): $e\n$st');
        return null;
      }
    });
  }

  // ---------------------------------------------------------------------
  // Buyurtma oqimlari
  //
  // Ilova HECH QACHON butun `orders` tugunini yuklab olmaydi. Har bir
  // ekran o'ziga kerak bo'lgan tor kesmani so'raydi:
  //
  //  * kundalik ish ekranlari - faqat tugallanmagan buyurtmalar
  //    (+ bugun yetkazilganlari);
  //  * hisobotlar - faqat kalendardan tanlangan davr;
  //  * mijoz tarixi - faqat o'sha telefon raqami.
  //
  // Natijada trafik buyurtmalar umumiy soniga emas, ekranda haqiqatda
  // ko'rinadigan ma'lumotga bog'liq bo'ladi.
  // ---------------------------------------------------------------------

  /// Har bir filialning o'z so'rovlar reyestri. Boshqaruvchi filialni
  /// almashtirganda oldingi filial oqimlari yopilmaydi: qaytib kelganda
  /// ma'lumot darhol tayyor bo'ladi va tarmoqdan faqat o'zgarishlar keladi
  /// (filiallar 3 tadan oshmaydi).
  static final Map<String, OrdersQueryRegistry> _registries = {};

  OrdersQueryRegistry get _registry =>
      _registries.putIfAbsent(_branchId, OrdersQueryRegistry.new);

  DatabaseReference get _ordersRef => _db.ref(_ordersPath);

  /// Hali yetkazilmagan (ish jarayonidagi) buyurtma holatlari.
  ///
  /// `ishniBoshlash` bu yerda yo'q: u alohida bosqich sifatida
  /// ishlatilmaydi (buyurtma to'g'ridan-to'g'ri yuvishga tushadi), ya'ni
  /// uning uchun tinglovchi ochish behuda.
  static const _openStatuses = [
    OrderStatus.olibKelish,
    OrderStatus.yuvishda,
    OrderStatus.yetgazishgaTayyor,
  ];

  /// Ish jarayonidagi barcha buyurtmalar.
  ///
  /// Firebase bitta so'rovda "yetgazilmagan"ni ajrata olmaydi (`!=` yo'q),
  /// shu sabab har bir holat uchun alohida tor so'rov ochilib, natijalar
  /// birlashtiriladi. Ular kesishmaydi, ya'ni jami hajm aynan ochiq
  /// buyurtmalar soniga teng.
  Stream<List<Order>> streamActiveOrders() {
    return _registry.merged(
      'active',
      [
        for (final status in _openStatuses)
          () => _registry.query(
                'status:${status.key}',
                () => _ordersRef.orderByChild('status').equalTo(status.key),
                keepAlive: true,
                // Kundalik ish ma'lumoti oflayn ham tayyor turishi kerak.
                syncOffline: true,
              ),
      ],
      keepAlive: true,
    );
  }

  /// Kundalik ish ekranlari uchun: ochiq buyurtmalar + bugun yetkazilgani.
  /// "Yetgazildi" ro'yxati va bugungi statistika uchun shuncha yetarli.
  Stream<List<Order>> streamWorkdayOrders() {
    final today = startOfDay(DateTime.now()).millisecondsSinceEpoch;
    // Kalit ichida sana bor, ya'ni yarim tunda yangi kalit paydo bo'ladi.
    // Shu sabab bu so'rov `keepAlive`/`keepSynced` QILINMAYDI - aks holda
    // kechagi so'rov obunachisiz qolgani holda sinxronlanib turaverardi.
    return _registry.merged(
      'workday:$today',
      [
        streamActiveOrders,
        () => _registry.query(
              'deliveredFrom:$today',
              () => _ordersRef
                  .orderByChild('deliveredAt')
                  .startAt(today.toDouble()),
            ),
      ],
    );
  }

  /// Hisobot uchun BIR MARTALIK va ANIQ o'qish.
  ///
  /// Oqim (stream) avval keshdagi qiymatni beradi, server javobi esa
  /// biroz keyin keladi. Kunlik chek chiqarishda bu yaramaydi: qog'ozga
  /// yarim ma'lumot tushib qolishi mumkin. Shu sabab bu yerda har bir
  /// so'rov `get()` bilan bajariladi - u serverdan eng so'nggi holatni
  /// oladi (aloqa bo'lmasa keshdan qaytaradi).
  ///
  /// Kuzatuvchi (listener) ochilmaydi, ya'ni bu chaqiruv ortidan davomiy
  /// trafik qolmaydi.
  Future<List<Order>> fetchPeriodOrders(DateTime start, DateTime end) async {
    final from = start.millisecondsSinceEpoch.toDouble();
    final to = end.millisecondsSinceEpoch.toDouble();

    Query between(String field) =>
        _ordersRef.orderByChild(field).startAt(from).endAt(to);

    final queries = <Query>[
      // Ish jarayonidagilar - sexdagi ish hajmi shulardan hisoblanadi.
      for (final status in _openStatuses)
        _ordersRef.orderByChild('status').equalTo(status.key),
      between('deliveredAt'),
      between('createdAt'),
      // Shu kuni sexga kelgan buyurtmalar - savdo shular bo'yicha.
      between('arrivedAt'),
      // Pul aynan shu kuni kelgan buyurtmalar (eskisi bo'lsa ham).
      between('lastPaymentAt'),
    ];

    final snapshots = await Future.wait(queries.map((query) => query.get()));

    // Bir buyurtma bir nechta so'rovga tushishi mumkin - ID bo'yicha
    // birlashtiriladi.
    final byId = <int, Order>{};
    for (final snapshot in snapshots) {
      for (final child in snapshot.children) {
        final key = child.key;
        final value = child.value;
        if (key == null || value is! Map) continue;
        try {
          final order = Order.fromMap(key, value);
          byId[order.id] = order;
        } catch (e, st) {
          // Bitta buzilgan yozuv butun hisobotni yo'qotmasin.
          debugPrint('Buyurtmani o\'qib bo\'lmadi ($key): $e\n$st');
        }
      }
    }

    return byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  }

  /// Tanlangan davrda yetkazilgan buyurtmalar - pul hisobi uchun aniq
  /// kesma (qarzdorlar, kunlik/oylik daromad).
  Stream<List<Order>> streamDeliveredBetween(DateTime start, DateTime end) {
    final from = start.millisecondsSinceEpoch;
    final to = end.millisecondsSinceEpoch;
    return _registry.query(
      'delivered:$from:$to',
      () => _ordersRef
          .orderByChild('deliveredAt')
          .startAt(from.toDouble())
          .endAt(to.toDouble()),
    );
  }

  /// Hisobot ekranlari uchun davr kesmasi: tanlangan oraliqda yetkazilgan
  /// buyurtmalar + hali tugallanmaganlari.
  ///
  /// Tugallanmaganlari ham kerak, chunki sexdagi ish hajmi (nechi m²
  /// yuvildi) buyurtma yetkazilishidan oldin bajariladi.
  ///
  /// Oraliq oxiri o'tmishda bo'lsa kichik zaxira qo'shiladi: oy oxirida
  /// yuvilib, keyingi oy boshida yetkazilgan buyurtma hisobdan tushib
  /// qolmasligi uchun. Joriy davr uchun zaxira kerak emas - u buyurtmalar
  /// hali ochiq va birinchi so'rovga tushadi.
  Stream<List<Order>> streamPeriodOrders(DateTime start, DateTime end) {
    final now = DateTime.now();
    final queryEnd = end.isAfter(now) ? end : end.add(const Duration(days: 10));
    final from = start.millisecondsSinceEpoch;
    final to = end.millisecondsSinceEpoch;
    return _registry.merged(
      'period:$from:$to',
      [
        streamActiveOrders,
        () => streamDeliveredBetween(start, queryEnd),
        // Shu davrda YARATILGAN buyurtmalar. Keyingi oyda yetkazilgan
        // bo'lsa ham, "yangi buyurtma" sanog'i va sexdagi ish hajmi
        // aynan shu davrga tegishli.
        () => streamCreatedBetween(start, end),
        // Shu davrda SEXGA KELGAN buyurtmalar - savdo aynan shular
        // bo'yicha hisoblanadi (oldinroq yaratilgan bo'lishi mumkin).
        () => _registry.query(
              'arrived:$from:$to',
              () => _ordersRef
                  .orderByChild('arrivedAt')
                  .startAt(from.toDouble())
                  .endAt(to.toDouble()),
            ),
        // Shu davrda pul kelgan buyurtmalar. Ular ancha oldin yaratilgan
        // yoki yetkazilgan bo'lishi mumkin, ya'ni yuqoridagi so'rovlarga
        // tushmaydi - lekin pul aynan shu davrda olingan.
        () => _registry.query(
              'paid:$from:$to',
              () => _ordersRef
                  .orderByChild('lastPaymentAt')
                  .startAt(from.toDouble())
                  .endAt(to.toDouble()),
            ),
      ],
    );
  }

  /// Maosh hisobi uchun: davr buyurtmalari + omborxonadagilar.
  ///
  /// Omborxonaga tushgan buyurtma uzoq turadi - u davr so'rovlariga
  /// (yaratilgan, kelgan, yetkazilgan) tushmasligi mumkin, lekin uni yuvgan
  /// va qadoqlagan xodimlarning ishbayi aynan shu davrga tegishli.
  Stream<List<Order>> streamPayrollOrders(DateTime start, DateTime end) {
    final from = start.millisecondsSinceEpoch;
    final to = end.millisecondsSinceEpoch;
    return _registry.merged(
      'payroll:$from:$to',
      [
        () => streamPeriodOrders(start, end),
        streamWarehouseOrders,
      ],
    );
  }

  /// Tanlangan davrda YARATILGAN buyurtmalar - boshqaruv panelidagi
  /// buyurtmalar ro'yxati uchun.
  Stream<List<Order>> streamCreatedBetween(DateTime start, DateTime end) {
    final from = start.millisecondsSinceEpoch;
    final to = end.millisecondsSinceEpoch;
    return _registry.query(
      'created:$from:$to',
      () => _ordersRef
          .orderByChild('createdAt')
          .startAt(from.toDouble())
          .endAt(to.toDouble()),
    );
  }

  /// Yopilmagan qarzi bor buyurtmalar - sanadan qat'i nazar hammasi.
  ///
  /// Aynan `debtAmount` bo'yicha so'raladi: qarzdorlar ro'yxati uchun bu
  /// eng tor kesma (qarzdorlar kam bo'ladi) va hech bir qarz sana filtri
  /// tufayli ko'rinmay qolmaydi. Kalendar tanlovi shu ro'yxatni qurilmada
  /// filtrlaydi.
  Stream<List<Order>> streamOpenDebts() {
    return _registry.query(
      'debts',
      // Qarzi 0 bo'lgan (yoki umuman maydoni yo'q) buyurtmalar tushmaydi.
      () => _ordersRef.orderByChild('debtAmount').startAt(0.5),
    );
  }

  /// Omborxonadagi buyurtmalar.
  ///
  /// Ular kundalik oqimga (`streamActiveOrders`) KIRMAYDI - aks holda uzoq
  /// turgan yuklar har bir telefonda kun bo'yi qayta-qayta yuklanardi.
  /// Bu so'rov faqat Omborxona bo'limi ochiq turganda ishlaydi.
  Stream<List<Order>> streamWarehouseOrders() {
    return _registry.query(
      'status:${OrderStatus.omborxona.key}',
      () =>
          _ordersRef.orderByChild('status').equalTo(OrderStatus.omborxona.key),
    );
  }

  /// Uzoq olib ketilmagan tayyor buyurtmani omborxonaga o'tkazadi.
  ///
  /// Buni har bir telefon o'zi bajaradi (server shart emas). Bir
  /// vaqtda bir nechta telefon yozsa ham natija bir xil: tarix
  /// yozuvining kaliti oldindan aniq (`warehouse_<tayyor bo'lgan vaqt>`),
  /// ya'ni yozuv takrorlanmaydi, faqat ustidan yoziladi.
  Future<void> moveToWarehouse(Order order) async {
    if (order.status != OrderStatus.yetgazishgaTayyor) return;
    final cycle = order.readyAt ?? order.createdAt;
    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update({
      'status': OrderStatus.omborxona.key,
      'warehouseAt': ServerValue.timestamp,
      'history/warehouse_$cycle': {
        'type': 'status_changed',
        'byEmployeeId': '',
        'byName': 'Avtomatik',
        'at': ServerValue.timestamp,
        'fromStatus': OrderStatus.yetgazishgaTayyor.key,
        'toStatus': OrderStatus.omborxona.key,
        'note': 'Uzoq olib ketilmagani uchun omborxonaga o\'tkazildi',
      },
    }));
  }

  /// Bitta mijozning barcha buyurtmalari - telefon raqami bo'yicha aniq
  /// so'rov, ya'ni butun bazani yuklash shart emas.
  Stream<List<Order>> streamOrdersByPhone(String phone) {
    final normalized = normalizePhone(phone);
    if (normalized.isEmpty) return Stream.value(const []);
    return _registry.query(
      'phone:$normalized',
      () => _ordersRef.orderByChild('customerPhone').equalTo(normalized),
    );
  }

  /// Qidiruv uchun bitta buyurtmani raqami bo'yicha olib keladi.
  Future<Order?> fetchOrderById(int orderId) async {
    try {
      final snapshot = await _ordersRef.child('$orderId').get();
      final raw = snapshot.value;
      if (raw is! Map) return null;
      return Order.fromMap('$orderId', raw);
    } catch (e) {
      debugPrint('Buyurtmani topib bo\'lmadi ($orderId): $e');
      return null;
    }
  }

  /// Xatolikdan keyin qayta ulanish - ochiq so'rovlar qayta ishga tushadi.
  void retryAllOrders() => _registry.restartAll();

  /// Tizimdan chiqishda chaqiriladi: barcha ochiq so'rovlar yopiladi, aks
  /// holda ular endi ruxsati yo'q ma'lumotni kuzatib turaverardi.
  static Future<void> disposeShared() async {
    final registries = List.of(_registries.values);
    _registries.clear();
    for (final registry in registries) {
      await registry.disposeAll();
    }
  }

  Future<int> createOrder({
    required String customerName,
    required String customerPhone,
    String address = '',
    DateTime? deadline,
    required DeliveryType deliveryType,
    required List<NewOrderItemDraft> items,
    required String createdBy,
    required String createdByName,
    String? comment,
    double? pickupLat,
    double? pickupLng,
    String pickupDriverId = '',
    String pickupDriverName = '',
  }) async {
    // Buyurtma raqami serverdagi umumiy hisoblagichdan olinadi - shu sabab
    // yangi buyurtma yaratish uchun internet SHART (raqamni oldindan
    // taxmin qilib bo'lmaydi, aks holda ikki xodimda bir xil raqam
    // chiqib qolardi). Aloqa bo'lmasa uzoq kutib turmay, tushunarli
    // xatolik bilan qaytamiz.
    final counterRef = _db.ref('$_branchPath/counters/orderId');
    final result = await awaitOrFail(counterRef.runTransaction((current) {
      final next = (current as int? ?? 0) + 1;
      return Transaction.success(next);
    }));
    final orderId = result.snapshot.value as int;

    final itemsMap = <String, Object?>{};
    var totalPrice = 0.0;
    for (var i = 0; i < items.length; i++) {
      final draft = items[i];
      final index = i + 1;
      itemsMap['$index'] = draft.toFirebase(
        itemId: '$orderId/$index',
        createdBy: createdBy,
      );
      totalPrice += draft.price;
    }

    // "Ishni boshlash" endi alohida bosqich sifatida ishlatilmaydi: o'zi
    // kelgan mijoz buyurtmasi to'g'ridan-to'g'ri yuvishga, olib kelinishi
    // kerak bo'lgani esa "Olib kelish"ga tushadi (qabul qilingach yana
    // to'g'ridan-to'g'ri yuvishga o'tadi - qarang: advanceStatus). Shundan
    // keyin har bir mahsulot Yuvish/Qadoqlash bo'limlarida mustaqil
    // siljiydi - buyurtmaning umumiy holati faqat barcha mahsulot "tayyor"
    // bo'lganda avtomatik yangilanadi (qarang: updateItemStatus).
    final initialStatus = deliveryType == DeliveryType.olibKelish
        ? OrderStatus.olibKelish
        : OrderStatus.yuvishda;

    final trimmedComment = comment?.trim() ?? '';
    final history = <String, Object?>{
      '0': {
        'type': 'order_created',
        'byEmployeeId': createdBy,
        'byName': createdByName,
        'at': ServerValue.timestamp,
        'toStatus': initialStatus.key,
      },
    };
    // Olib keluvchi yaratishning o'zida tanlangan bo'lishi mumkin.
    final withDriver =
        initialStatus == OrderStatus.olibKelish && pickupDriverId.isNotEmpty;
    if (withDriver) {
      history['1'] = {
        'type': 'driver_assigned',
        'byEmployeeId': createdBy,
        'byName': createdByName,
        'at': ServerValue.timestamp,
        'note': '${DriverStage.pickup.role}: $pickupDriverName',
      };
    }

    await awaitOrQueue(_db.ref('$_ordersPath/$orderId').set({
      'id': orderId,
      'customerName': customerName.trim(),
      'customerPhone': normalizePhone(customerPhone),
      'address': address.trim(),
      if (deadline != null) 'deadline': deadline.millisecondsSinceEpoch,
      'deliveryType': deliveryType.key,
      'status': initialStatus.key,
      'createdBy': createdBy,
      'createdByName': createdByName,
      'createdAt': ServerValue.timestamp,
      // Sexga kelgan payt - savdo shu sana bo'yicha hisoblanadi. O'zi
      // kelgan mijozda - hozir, olib kelinadiganida - qabul qilinganda.
      if (initialStatus == OrderStatus.yuvishda)
        'arrivedAt': ServerValue.timestamp,
      'items': itemsMap,
      'itemCount': items.length,
      'totalPrice': som(totalPrice),
      // Eski buyurtmadan meros olingan GPS - shunda dastavchik birinchi
      // safardanoq "Yo'lga chiqish" tugmasini ko'radi va yetgazma
      // ro'yxatida masofa hisoblanadi.
      if (pickupLat != null && pickupLng != null) ...{
        'pickupLat': pickupLat,
        'pickupLng': pickupLng,
      },
      if (withDriver) ...{
        'pickupDriverId': pickupDriverId,
        'pickupDriverName': pickupDriverName,
        'pickupDriverAt': ServerValue.timestamp,
      },
      'history': history,
      if (trimmedComment.isNotEmpty)
        'comments': {
          '0': {
            'text': trimmedComment,
            'authorId': createdBy,
            'authorName': createdByName,
            'createdAt': ServerValue.timestamp,
          },
        },
    }));

    return orderId;
  }

  static const _timestampFieldForStatus = {
    OrderStatus.ishniBoshlash: 'pickedUpAt',
    OrderStatus.yuvishda: 'washStartedAt',
    OrderStatus.yetgazishgaTayyor: 'readyAt',
    OrderStatus.yetgazildi: 'deliveredAt',
  };

  /// Buyurtma darajasidagi (mahsulotlarga bog'liq bo'lmagan) holat
  /// o'zgarishlari uchun - hozircha faqat "Olib kelish -> Yuvishda"
  /// (Qabul qilindi) shu orqali amalga oshiriladi.
  Future<void> advanceStatus({
    required Order order,
    required OrderStatus toStatus,
    required String byEmployeeId,
    required String byName,
    double? pickupLat,
    double? pickupLng,
  }) async {
    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    final timestampField = _timestampFieldForStatus[toStatus];

    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update({
      'status': toStatus.key,
      if (timestampField != null) timestampField: ServerValue.timestamp,
      if (order.status == OrderStatus.olibKelish &&
          toStatus == OrderStatus.yuvishda &&
          order.arrivedAt == null)
        'arrivedAt': ServerValue.timestamp,
      // Manzil mijozning eski buyurtmasidan meros olingan bo'lsa, shu
      // buyurtmaga ham ko'chiriladi - keyin yetgazishda qidirish shart
      // bo'lmaydi, buyurtma o'zicha to'liq bo'ladi.
      if (pickupLat != null) 'pickupLat': pickupLat,
      if (pickupLng != null) 'pickupLng': pickupLng,
      'history/$historyKey': {
        'type': 'status_changed',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'fromStatus': order.status.key,
        'toStatus': toStatus.key,
      },
    }));
  }

  /// Bitta mahsulotning sexdagi holatini o'zgartiradi. Shu o'zgarish
  /// natijasida buyurtmadagi BARCHA mahsulot "Tayyor" bo'lib qolsa,
  /// buyurtmaning umumiy holati ham avtomatik "Yetgazishga tayyor"ga
  /// o'tadi (qo'lda tugma bosish shart emas).
  Future<void> updateItemStatus({
    required Order order,
    required OrderItem item,
    required ItemStatus toStatus,
    String? rewashReason,
    required String byEmployeeId,
    required String byName,
  }) async {
    final updates = <String, Object?>{
      'items/${item.key}/status': toStatus.key,
    };
    final trimmedReason = rewashReason?.trim() ?? '';
    if (trimmedReason.isNotEmpty) {
      updates['items/${item.key}/rewashReason'] = trimmedReason;
    }

    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    updates['history/$historyKey'] = _itemStatusEntry(
      item,
      toStatus,
      byEmployeeId: byEmployeeId,
      byName: byName,
      note: trimmedReason,
    );

    if (_becomesReady(order, {item.key}, toStatus)) {
      updates['status'] = OrderStatus.yetgazishgaTayyor.key;
      updates['readyAt'] = ServerValue.timestamp;
    }

    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update(updates));
  }

  /// Bir nechta xizmatni (bir necha buyurtmadan) bir yo'la keyingi
  /// bosqichga o'tkazadi - Yuvish va Qadoqlash bo'limlaridagi ommaviy
  /// belgilash.
  ///
  /// Har bir xizmat uchun tarixga alohida yozuv tushadi, ya'ni statistika
  /// bittalab o'tkazilgandagidek hisoblanadi. Hammasi bitta atomik yozuv.
  Future<void> updateItemsStatus({
    required List<BulkGroup> groups,
    required ItemStatus toStatus,
    required String byEmployeeId,
    required String byName,
  }) async {
    final updates = <String, Object?>{};
    for (final (:order, :items) in groups) {
      if (items.isEmpty) continue;
      final base = '$_ordersPath/${order.id}';
      for (final item in items) {
        final historyKey = _db.ref('$base/history').push().key!;
        updates['$base/items/${item.key}/status'] = toStatus.key;
        updates['$base/history/$historyKey'] = _itemStatusEntry(
          item,
          toStatus,
          byEmployeeId: byEmployeeId,
          byName: byName,
        );
      }
      if (_becomesReady(order, {for (final i in items) i.key}, toStatus)) {
        updates['$base/status'] = OrderStatus.yetgazishgaTayyor.key;
        updates['$base/readyAt'] = ServerValue.timestamp;
      }
    }
    if (updates.isEmpty) return;
    await awaitOrQueue(_db.ref().update(updates));
  }

  Map<String, Object?> _itemStatusEntry(
    OrderItem item,
    ItemStatus toStatus, {
    required String byEmployeeId,
    required String byName,
    String note = '',
  }) =>
      {
        'type': 'item_status_changed',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'fromStatus': item.status.key,
        'toStatus': toStatus.key,
        'itemProductName': item.productName,
        'itemKey': item.key,
        if (note.isNotEmpty) 'note': note,
      };

  /// O'zgarishdan keyin buyurtmaning BARCHA xizmati tayyor bo'ladimi -
  /// shunda buyurtma o'zi "Yetgazishga tayyor"ga o'tadi.
  static bool _becomesReady(
    Order order,
    Set<String> changedKeys,
    ItemStatus toStatus,
  ) {
    final allReadyNow = order.items.every(
      (i) => changedKeys.contains(i.key)
          ? toStatus == ItemStatus.tayyor
          : i.status == ItemStatus.tayyor,
    );
    return allReadyNow && order.status != OrderStatus.yetgazishgaTayyor;
  }

  /// Mavjud buyurtmaga yangi mahsulot(lar) qo'shadi - Yuvish yoki Olib
  /// kelish bo'limidan "Mahsulot qo'shish" orqali. Tranzaksiya orqali
  /// ishlaydi, shunda ikki xodim bir vaqtda mahsulot qo'shsa ham kalitlar
  /// to'qnashmaydi.
  Future<void> addItemsToOrder({
    required int orderId,
    required List<NewOrderItemDraft> items,
    required String createdBy,
    required String createdByName,
  }) async {
    if (items.isEmpty) return;
    final ref = _db.ref('$_ordersPath/$orderId');
    final historyKey = _db.ref('$_ordersPath/$orderId/history').push().key!;
    // Tranzaksiya server bilan ishlaydi (bir vaqtda ikki xodim xizmat
    // qo'shsa kalitlar to'qnashmasligi uchun) - aloqa bo'lmasa uzoq
    // kutmay, tushunarli xatolik bilan qaytamiz.
    await awaitOrFail(ref.runTransaction((current) {
      if (current == null) return Transaction.success(current);
      final map = Map<String, dynamic>.from(current as Map);
      final existingItems = asFirebaseMap(map['items']);

      var maxKey = 0;
      for (final key in existingItems.keys) {
        final n = int.tryParse(key) ?? 0;
        if (n > maxKey) maxKey = n;
      }

      var totalPrice = (map['totalPrice'] as num?)?.toDouble() ?? 0;
      final newItemsMap = Map<String, dynamic>.from(existingItems);
      for (var i = 0; i < items.length; i++) {
        final draft = items[i];
        final index = maxKey + i + 1;
        newItemsMap['$index'] = draft.toFirebase(
          itemId: '$orderId/$index',
          createdBy: createdBy,
        );
        totalPrice += draft.price;
      }

      final existingHistory = asFirebaseMap(map['history']);
      final newHistory = Map<String, dynamic>.from(existingHistory);
      newHistory[historyKey] = {
        'type': 'item_updated',
        'byEmployeeId': createdBy,
        'byName': createdByName,
        'at': ServerValue.timestamp,
        'note': items.length == 1
            ? '${items.first.productName} qo\'shildi'
            : '${items.length} ta mahsulot qo\'shildi',
      };
      map['history'] = newHistory;

      map['items'] = newItemsMap;
      map['totalPrice'] = som(totalPrice);
      map['itemCount'] = newItemsMap.length;
      // "Yetgazishga tayyor" (yoki omborxonadagi) buyurtmaga yangi, hali
      // yuvilmagan xizmat qo'shilsa - u sexga qaytadi, yetgazma
      // navbatida qolib ketmaydi.
      if (map['status'] == OrderStatus.yetgazishgaTayyor.key ||
          map['status'] == OrderStatus.omborxona.key) {
        map['status'] = OrderStatus.yuvishda.key;
      }
      return Transaction.success(map);
    }));
  }

  /// Xizmatning o'lchamini va narxini yangilaydi (yoki noto'g'ri
  /// kiritilganini tuzatadi). Boshqa [newProduct] berilsa xizmat turi ham
  /// almashadi - masalan "Gilam" o'rniga "Palos" tanlansa.
  ///
  /// O'lchash xizmat HOLATINI o'zgartirmaydi: u "Yuvishda" qolaveradi va
  /// faqat "Yuvildi" bosilganda qadoqlashga o'tadi. Yuvish ishi ham o'sha
  /// tugmani bosgan xodimga yoziladi - o'lchagan yoki qo'shgan odamga emas.
  Future<void> updateItemMeasurement({
    required Order order,
    required OrderItem item,
    required String hajm,
    required double price,
    required MeasureUnit unit,
    required double quantity,
    Product? newProduct,
    required String byEmployeeId,
    required String byName,
  }) async {
    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    final product = newProduct != null && newProduct.id != item.productId
        ? newProduct
        : null;
    final productChanged = product != null && product.name != item.productName;
    final oldLabel = item.isMeasured
        ? '${item.hajm} (${fmtSom(item.price)})'
        : 'o\'lchanmagan';

    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update({
      'items/${item.key}/hajm': hajm,
      'items/${item.key}/price': som(price),
      'items/${item.key}/unit': unit.key,
      'items/${item.key}/quantity': quantity,
      if (product != null) ...{
        'items/${item.key}/productId': product.id,
        'items/${item.key}/productName': product.name,
        // Qo'lda kiritilgan xizmatning narxi o'zida saqlanadi; ro'yxatdagi
        // xizmatga almashtirilsa - o'chiriladi.
        'items/${item.key}/custom':
            product.isCustom ? product.toPricingMap() : null,
      },
      // Jami xizmatlardan qaytadan yig'iladi va butun so'mga keltiriladi:
      // eski kasrli yozuvlar bo'lsa ham shu yerda o'zi tuzaladi.
      'totalPrice': som(order.items.fold<double>(0,
          (sum, i) => sum + (i.key == item.key ? som(price) : som(i.price)))),
      'history/$historyKey': {
        'type': 'item_updated',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'itemProductName': product?.name ?? item.productName,
        'itemKey': item.key,
        'note': productChanged
            ? '${item.productName} → ${product.name} · $oldLabel → $hajm (${fmtSom(price)})'
            : '$oldLabel → $hajm (${fmtSom(price)})',
      },
    }));
  }

  /// Buyurtmadan bitta xizmatni butunlay o'chiradi va umumiy narxni
  /// qayta hisoblaydi. Xizmat kalitlari qayta raqamlanmaydi - qolgan
  /// xizmatlarning ID raqami ("6/2") o'zgarmasligi kerak.
  Future<void> deleteItem({
    required Order order,
    required OrderItem item,
    required String byEmployeeId,
    required String byName,
  }) async {
    // Buyurtmaning yagona xizmati o'chirilmaydi: bo'sh buyurtma sexda
    // "xizmatsiz" osilib qolardi. Bunday holda buyurtma bekor qilinadi.
    final remaining = order.items.where((i) => i.key != item.key).toList();
    if (remaining.isEmpty) {
      throw StateError('Buyurtmaning yagona xizmatini o\'chirib bo\'lmaydi.');
    }
    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;

    // Oxirgi "tayyor emas" xizmat o'chirilgan bo'lsa, buyurtma sexda
    // osilib qolmasligi kerak - qolganlarining hammasi tayyor bo'lsa
    // darhol "Yetgazishga tayyor"ga o'tadi.
    final allReadyNow = remaining.isNotEmpty &&
        remaining.every((i) => i.status == ItemStatus.tayyor);
    // Faqat sexdagi buyurtma "Tayyor" ga o'tadi. Omborxonadagi buyurtma
    // allaqachon tayyor - u yerdan qaytib chiqib ketmasligi kerak.
    final becomesReady = allReadyNow && order.status.isInWorkshop;

    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update({
      'items/${item.key}': null,
      'totalPrice':
          som(remaining.fold<double>(0, (sum, i) => sum + som(i.price))),
      'itemCount': remaining.length,
      if (becomesReady) 'status': OrderStatus.yetgazishgaTayyor.key,
      if (becomesReady) 'readyAt': ServerValue.timestamp,
      'history/$historyKey': {
        'type': 'item_deleted',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'itemProductName': item.productName,
        'itemKey': item.key,
        'note': item.isMeasured
            ? '${item.productName} (${item.hajm}) o\'chirildi'
            : '${item.productName} o\'chirildi',
      },
    }));
  }

  /// Topshirish sanasini belgilaydi - buyurtma qabul qilinayotganda
  /// (sana majburiy bo'lgan bosqichda) ishlatiladi.
  Future<void> setDeadline({
    required int orderId,
    required DateTime deadline,
    required String byEmployeeId,
    required String byName,
  }) async {
    final historyKey = _db.ref('$_ordersPath/$orderId/history').push().key!;
    await awaitOrQueue(_db.ref('$_ordersPath/$orderId').update({
      'deadline': deadline.millisecondsSinceEpoch,
      'history/$historyKey': {
        'type': 'item_updated',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'note':
            'Topshirish sanasi belgilandi: ${deadline.day.toString().padLeft(2, '0')}.'
                '${deadline.month.toString().padLeft(2, '0')}.${deadline.year}',
      },
    }));
  }

  /// Dastavchik "Olib kelish" bosqichida turgan buyurtma uchun GPS
  /// koordinatalarini saqlaydi - "Qabul qilindi" tugmasi shundan keyingina
  /// faollashadi.
  Future<void> savePickupLocation({
    required int orderId,
    required double latitude,
    required double longitude,
  }) async {
    await awaitOrQueue(_db.ref('$_ordersPath/$orderId').update({
      'pickupLat': latitude,
      'pickupLng': longitude,
    }));
  }

  Future<void> addItemComment({
    required int orderId,
    required String itemKey,
    required String text,
    required String authorId,
    required String authorName,
  }) async {
    final ref = _db.ref('$_ordersPath/$orderId/items/$itemKey/comments').push();
    // Aloqa yo'q bo'lsa ham ekran qotib qolmasin - izoh navbatga tushadi.
    await awaitOrQueue(ref.set({
      'text': text.trim(),
      'authorId': authorId,
      'authorName': authorName,
      'createdAt': ServerValue.timestamp,
    }));
  }

  /// Yetgazma bo'limida "Yetgazildi" bosilib, to'lov kiritilgach chaqiriladi.
  /// Yetgazildi deb belgilaydi. To'liq summa olinmagan bo'lsa, farq
  /// [debtAmount] (mijoz keyin to'laydi) yoki [discountAmount] (kechirildi)
  /// sifatida aniq yoziladi - taxmin qilinmaydi, chunki ikkalasining
  /// moliyaviy ma'nosi butunlay boshqa.
  /// Xizmatlarni mijozga topshiradi.
  ///
  /// Buyurtma bir yo'la ham, bo'lib-bo'lib ham topshirilishi mumkin:
  /// 5 ta gilamning 3 tasi tayyor bo'lsa, o'sha uchtasini hozir berib,
  /// qolganini keyin yetkazish mumkin.
  ///
  /// Buyurtmaning o'zi FAQAT hamma xizmat topshirilgandan keyin
  /// "Yetgazildi" bo'ladi. Qarz va skidka ham shundagina yoziladi -
  /// oraliqda qoldiq hali olinmagan pul bo'lib turadi, qarz emas.
  ///
  /// [paymentAmount] - aynan shu paytda olingan pul (0 bo'lishi mumkin:
  /// mijoz oldindan to'lagan bo'lishi mumkin).
  Future<void> deliverItems({
    required Order order,
    required List<OrderItem> items,
    required String paymentMethod,
    required double paymentAmount,
    double debtAmount = 0,
    double discountAmount = 0,
    required String byEmployeeId,
    required String byName,
  }) async {
    // Bazaga faqat butun so'm tushadi.
    paymentAmount = som(paymentAmount);
    debtAmount = som(debtAmount);
    discountAmount = som(discountAmount);
    final delivering = items.where((i) => !i.isDelivered).toList();
    final keys = delivering.map((i) => i.key).toSet();
    // Shu topshirishdan keyin qolganlari.
    final left =
        order.items.where((i) => !i.isDelivered && !keys.contains(i.key));
    final finishes = left.isEmpty;

    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    final cash = <String, Object?>{};
    final updates = <String, Object?>{
      for (final item in delivering) ...{
        'items/${item.key}/deliveredAt': ServerValue.timestamp,
        'items/${item.key}/deliveredBy': byEmployeeId,
        'items/${item.key}/deliveredByName': byName,
      },
      ..._paymentUpdates(
        order,
        amount: paymentAmount,
        method: paymentMethod,
        kind: PaymentKind.delivery,
        byEmployeeId: byEmployeeId,
        byName: byName,
        cash: cash,
      ),
    };

    final money = paymentAmount > 0
        ? '$paymentMethod orqali ${fmtSom(paymentAmount)} qabul qilindi'
        : 'qo\'shimcha to\'lovsiz';

    if (finishes) {
      updates['status'] = OrderStatus.yetgazildi.key;
      updates['deliveredAt'] = ServerValue.timestamp;
      // Eski ekranlar uchun saqlanadi - pul hisobi endi `payments`
      // ro'yxati bo'yicha yuritiladi.
      updates['paymentMethod'] = paymentMethod;
      updates['debtAmount'] = debtAmount;
      updates['discountAmount'] = discountAmount;
      updates['history/$historyKey'] = {
        'type': 'status_changed',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'fromStatus': order.status.key,
        'toStatus': OrderStatus.yetgazildi.key,
        'note': [
          money,
          if (debtAmount > 0) 'qarz: ${fmtSom(debtAmount)}',
          if (discountAmount > 0) 'skidka: ${fmtSom(discountAmount)}',
        ].join(' · '),
      };
    } else {
      updates['history/$historyKey'] = {
        'type': 'partial_delivery',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'note': '${delivering.length} ta xizmat topshirildi · $money',
      };
    }

    await _commitWithCash(order.id, updates, cash);
  }

  /// Mijoz sifatdan norozi bo'lgan xizmatlarni sexga qaytaradi.
  ///
  /// Buyurtma bekor qilinmaydi va yangi buyurtma ham ochilmaydi - o'sha
  /// buyurtmaning o'zi qaytadi. Mijozdagi chek raqami, olingan pul va
  /// tarix o'z joyida qoladi.
  ///
  /// Pulga UMUMAN tegilmaydi: qayta yuvish bizning xatoimizni tuzatish,
  /// shu sabab mijoz qayta to'lamaydi va olingan pul qaytarilmaydi
  /// (ya'ni o'tgan kunning daromadi ham o'zgarmaydi).
  ///
  /// [byPickup] - buyurtmani biz borib olib kelamizmi. true bo'lsa u
  /// "Olib kelish" ro'yxatiga tushadi, false bo'lsa (mijoz o'zi
  /// keltirgan) to'g'ridan-to'g'ri yuvishga o'tadi.
  Future<void> returnForRewash({
    required Order order,
    required List<OrderItem> items,
    required String reason,
    required bool byPickup,
    required String byEmployeeId,
    required String byName,
  }) async {
    if (items.isEmpty) return;
    final trimmed = reason.trim();
    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    final status = byPickup ? OrderStatus.olibKelish : OrderStatus.yuvishda;

    final updates = <String, Object?>{
      for (final item in items) ...{
        'items/${item.key}/status': ItemStatus.qaytaYuvildi.key,
        'items/${item.key}/rewashReason': trimmed,
        'items/${item.key}/reworkCount': item.reworkCount + 1,
        // Xizmat mijozda emas - qaytadan topshirilishi kerak.
        'items/${item.key}/deliveredAt': null,
        'items/${item.key}/deliveredBy': null,
        'items/${item.key}/deliveredByName': null,
        // Qayta yuvish qaytadan boshlanadi.
        'items/${item.key}/washStartedAt': null,
      },
      'status': status.key,
      // Buyurtma yana ish jarayonida - topshirilgan sana tozalanadi.
      'deliveredAt': null,
      'readyAt': null,
      'returnedAt': ServerValue.timestamp,
      'returnReason': trimmed,
      'returnedBy': byEmployeeId,
      'returnedByName': byName,
      'returnCount': order.returnCount + 1,
      // Yangi aylanish - olib kelish va yetkazish qaytadan biriktiriladi.
      'pickupDriverId': null,
      'pickupDriverName': null,
      'pickupDriverAt': null,
      'deliveryDriverId': null,
      'deliveryDriverName': null,
      'deliveryDriverAt': null,
      'history/$historyKey': {
        'type': 'order_returned',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'fromStatus': order.status.key,
        'toStatus': status.key,
        'note': '${items.length} ta xizmat qaytarildi · sabab: $trimmed',
      },
    };

    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update(updates));
  }

  /// Buyurtma(lar)ni dastavchiga biriktiradi. [driverId] bo'sh bo'lsa -
  /// biriktirish bekor qilinadi.
  ///
  /// Bir nechta buyurtma bitta atomik yozuvda: Nazorat bo'limida bir
  /// yo'la tanlab biriktirish uchun.
  Future<void> assignDriver({
    required List<Order> orders,
    required DriverStage stage,
    required String driverId,
    required String driverName,
    required String byEmployeeId,
    required String byName,
  }) async {
    if (orders.isEmpty) return;
    final field =
        stage == DriverStage.pickup ? 'pickupDriver' : 'deliveryDriver';
    final remove = driverId.isEmpty;
    final updates = <String, Object?>{};
    for (final order in orders) {
      final base = '$_ordersPath/${order.id}';
      final historyKey = _db.ref('$base/history').push().key!;
      updates['$base/${field}Id'] = remove ? null : driverId;
      updates['$base/${field}Name'] = remove ? null : driverName;
      updates['$base/${field}At'] = remove ? null : ServerValue.timestamp;
      updates['$base/history/$historyKey'] = {
        'type': 'driver_assigned',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'note': remove
            ? '${stage.label}: biriktirish bekor qilindi'
            : '${stage.role}: $driverName',
      };
    }
    await awaitOrQueue(_db.ref().update(updates));
  }

  /// Mijozdan pul qabul qilinganini yozadi.
  ///
  /// Buyurtmaning istalgan bosqichida ishlaydi: oldindan to'lov, qisman
  /// to'lov yoki qarzni yopish - hammasi bitta yo'l bilan. Har bir to'lov
  /// o'z sanasi bilan saqlangani uchun daromad aynan pul olingan kunga
  /// yoziladi.
  ///
  /// [forgiveRemainder] - topshirilgan buyurtmada qoldiqdan kam summa
  /// olinganda, qolgani kechirilishi. U chegirmaga qo'shiladi va qarz
  /// yopiladi, ya'ni buyurtma qarzdorlar ro'yxatidan chiqadi.
  Future<void> addPayment({
    required Order order,
    required double amount,
    required String method,
    required String byEmployeeId,
    required String byName,
    bool forgiveRemainder = false,
  }) async {
    final received = som(amount);
    final result = applyPayment(
      order: order,
      amount: received,
      forgiveRemainder: forgiveRemainder,
    );
    // Pul olinmagan va hech narsa kechirilmagan bo'lsa - yoziladigan
    // narsa yo'q. Nol summa faqat butun qarz skidka qilinganda ma'noli.
    if (received <= 0 && !result.forgiven) return;

    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    final note = [
      if (received > 0) '$method orqali ${fmtSom(received)} qabul qilindi',
      if (result.forgiven)
        'qolgan ${fmtSom(result.remaining)} skidka qilindi'
      else if (result.remaining > 0)
        'qoldi: ${fmtSom(result.remaining)}',
    ].join(' · ');

    final cash = <String, Object?>{};
    await _commitWithCash(
      order.id,
      {
        ..._paymentUpdates(
          order,
          amount: received,
          method: method,
          kind: result.delivered ? PaymentKind.debt : PaymentKind.advance,
          byEmployeeId: byEmployeeId,
          byName: byName,
          cash: cash,
        ),
        // Topshirilgan buyurtmadagi qoldiq - bu qarz. Qarzdorlar ro'yxati
        // aynan shu maydon bo'yicha tuziladi.
        if (result.delivered) 'debtAmount': result.debtAmount,
        if (result.forgiven) 'discountAmount': result.discountAmount,
        'history/$historyKey': {
          'type': received > 0 ? 'payment' : 'debt_forgiven',
          'byEmployeeId': byEmployeeId,
          'byName': byName,
          'at': ServerValue.timestamp,
          'note': note,
        },
      },
      cash,
    );
  }

  /// To'lov yozuvi uchun yangilanishlar (buyurtma tuguniga nisbatan).
  ///
  /// Eski buyurtmalarda to'lovlar alohida maydonlarda saqlangan edi.
  /// Birinchi yangi to'lov qo'shilganda ular ham umumiy ro'yxatga
  /// ko'chiriladi - aks holda eski pul hisobdan tushib qolardi.
  ///
  /// Pulni xodim olgan bo'lsa, u kassaga topshirilguncha xodimning
  /// hisobida turadi - [cash] ga shu hisobning yangilanishi qo'shiladi.
  /// Boshqaruvchi olgan pul to'g'ridan-to'g'ri kassada hisoblanadi.
  Map<String, Object?> _paymentUpdates(
    Order order, {
    required double amount,
    required String method,
    required PaymentKind kind,
    required String byEmployeeId,
    required String byName,
    required Map<String, Object?> cash,
  }) {
    final updates = <String, Object?>{};

    if (!order.hasStoredPayments) {
      for (final old in order.payments) {
        updates['payments/${old.key}'] = old.toMap();
      }
    }

    if (amount > 0) {
      final toCashbox = !Workspace.instance.isAdmin && byEmployeeId.isNotEmpty;
      final toKassa = Workspace.instance.isAdmin;
      final key = _db.ref('$_ordersPath/${order.id}/payments').push().key!;
      updates['payments/$key'] = {
        'amount': amount,
        'method': method,
        'at': ServerValue.timestamp,
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'kind': kind.key,
        if (toCashbox) 'toCashbox': true,
        if (toKassa) 'toKassa': true,
      };
      // Boshqaruvchi olgan pul to'g'ridan-to'g'ri asosiy kassaga tushadi.
      if (toKassa) {
        cash.addAll(_kassaPayment(
          order: order,
          method: method,
          amount: amount,
          byEmployeeId: byEmployeeId,
          byName: byName,
          note: '${order.code} · ${order.customerName}',
        ));
      }
      // Hisobot so'rovlari shu maydon bo'yicha ishlaydi: davr ichida pul
      // kelgan buyurtmalar aynan shundan topiladi.
      updates['lastPaymentAt'] = ServerValue.timestamp;
      if (toCashbox) {
        cash.addAll(CashService.collectUpdates(
          branchPath: _branchPath,
          employeeId: byEmployeeId,
          employeeName: byName,
          method: method,
          amount: amount,
        ));
      }
    }
    return updates;
  }

  /// Boshqaruvchi olgan (yoki o'chirgan) to'lov uchun asosiy kassa
  /// harakati - bazaning ildiziga nisbatan yo'llar.
  Map<String, Object?> _kassaPayment({
    required Order order,
    required String method,
    required double amount,
    required String byEmployeeId,
    required String byName,
    required String note,
  }) {
    final isCash = method == cashPaymentLabel;
    return FinanceService.kassaUpdates(
      db: _db,
      branchId: _branchId,
      type: KassaLogType.payment,
      cash: isCash ? amount : 0,
      card: isCash ? 0 : amount,
      byId: byEmployeeId,
      byName: byName,
      refId: '${order.id}',
      note: note,
    );
  }

  /// Buyurtma yangilanishlari va (bo'lsa) kassa yangilanishini bitta
  /// atomik yozuvda bajaradi: pul buyurtmaga yozilib, xodimning hisobiga
  /// tushmay qolishi (yoki aksincha) mumkin emas.
  Future<void> _commitWithCash(
    int orderId,
    Map<String, Object?> orderUpdates,
    Map<String, Object?> cash,
  ) {
    if (cash.isEmpty) {
      return awaitOrQueue(
          _db.ref('$_ordersPath/$orderId').update(orderUpdates));
    }
    return awaitOrQueue(_db.ref().update({
      for (final entry in orderUpdates.entries)
        '$_ordersPath/$orderId/${entry.key}': entry.value,
      ...cash,
    }));
  }

  /// Noto'g'ri kiritilgan to'lovni o'chiradi (faqat boshqaruvchi).
  ///
  /// Pul xodimning hisobiga tushgan bo'lsa, u yerdan ham ayiriladi.
  /// Topshirilgan buyurtmada qarz qaytadan hisoblanadi: olingan pul
  /// kamaygani uchun qoldiq qarzga qaytadi.
  Future<void> removePayment({
    required Order order,
    required OrderPayment payment,
    required String byEmployeeId,
    required String byName,
  }) async {
    final updates = <String, Object?>{};
    if (!order.hasStoredPayments) {
      for (final old in order.payments) {
        if (old.key == payment.key) continue;
        updates['payments/${old.key}'] = old.toMap();
      }
    } else {
      updates['payments/${payment.key}'] = null;
    }

    if (order.status == OrderStatus.yetgazildi) {
      final received = order.totalReceived - som(payment.amount);
      final rest = order.payableTotal - received;
      updates['debtAmount'] = rest > 0 ? som(rest) : 0;
    }

    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    updates['history/$historyKey'] = {
      'type': 'payment_removed',
      'byEmployeeId': byEmployeeId,
      'byName': byName,
      'at': ServerValue.timestamp,
      'note': '${payment.method} orqali olingan ${fmtSom(payment.amount)} '
          'o\'chirildi${payment.byName.isEmpty ? '' : ' (${payment.byName})'}',
    };

    final cash = <String, Object?>{};
    if (payment.toKassa) {
      cash.addAll(_kassaPayment(
        order: order,
        method: payment.method,
        amount: -som(payment.amount),
        byEmployeeId: byEmployeeId,
        byName: byName,
        note: "${order.code} · to'lov o'chirildi",
      ));
    }
    if (payment.toCashbox && payment.byEmployeeId.isNotEmpty) {
      cash.addAll(CashService.collectUpdates(
        branchPath: _branchPath,
        employeeId: payment.byEmployeeId,
        employeeName: payment.byName,
        method: payment.method,
        amount: -som(payment.amount),
      ));
    }
    await _commitWithCash(order.id, updates, cash);
  }

  Future<void> addComment({
    required int orderId,
    required String text,
    required String authorId,
    required String authorName,
  }) async {
    final ref = _db.ref('$_ordersPath/$orderId/comments').push();
    await awaitOrQueue(ref.set({
      'text': text.trim(),
      'authorId': authorId,
      'authorName': authorName,
      'createdAt': ServerValue.timestamp,
    }));
  }

  Future<void> deleteOrder(int orderId) async {
    await awaitOrQueue(_db.ref('$_ordersPath/$orderId').remove());
  }

  /// Buyurtmani bekor qiladi - bazadan o'chirmaydi.
  ///
  /// Buyurtma ish bo'limlaridan chiqadi, lekin mijoz tarixida sababi
  /// bilan saqlanib qoladi. Shu sabab [reason] majburiy.
  Future<void> cancelOrder({
    required Order order,
    required String reason,
    required String byEmployeeId,
    required String byName,
  }) async {
    final trimmed = reason.trim();
    final historyKey = _db.ref('$_ordersPath/${order.id}/history').push().key!;
    await awaitOrQueue(_db.ref('$_ordersPath/${order.id}').update({
      'status': OrderStatus.bekorQilindi.key,
      'cancelledAt': ServerValue.timestamp,
      'cancelReason': trimmed,
      'cancelledBy': byEmployeeId,
      'cancelledByName': byName,
      'history/$historyKey': {
        'type': 'status_changed',
        'byEmployeeId': byEmployeeId,
        'byName': byName,
        'at': ServerValue.timestamp,
        'fromStatus': order.status.key,
        'toStatus': OrderStatus.bekorQilindi.key,
        'note': 'Sabab: $trimmed',
      },
    }));
  }

  /// Buyurtmaning asosiy ma'lumotlarini tahrirlaydi (mahsulotlar, holat va
  /// tarixga tegmaydi). Muddat ixtiyoriy - null berilsa o'chiriladi.
  Future<void> updateOrderDetails({
    required int orderId,
    required String customerName,
    required String customerPhone,
    required String address,
    required DateTime? deadline,
    required DeliveryType deliveryType,
  }) async {
    await awaitOrQueue(_db.ref('$_ordersPath/$orderId').update({
      'customerName': customerName.trim(),
      'customerPhone': normalizePhone(customerPhone),
      'address': address.trim(),
      'deadline': deadline?.millisecondsSinceEpoch,
      'deliveryType': deliveryType.key,
    }));
  }
}
