import 'dart:async';

import 'package:flutter/material.dart';

import '../models/order.dart';
import '../services/order_service.dart';
import '../utils/customer_history.dart';

/// Mijozning eski buyurtmalaridan meros qolgan GPS manzilini topib,
/// [builder] ga uzatadi.
///
/// Umumiy `orders` oqimidan foydalanadi - ya'ni qo'shimcha Firebase
/// so'rovi ketmaydi, ro'yxat allaqachon xotirada. Qayta chizish faqat
/// topilgan manzil HAQIQATDA o'zgarganda bo'ladi: boshqa buyurtmadagi
/// har bir o'zgarish butun ekranni qayta chizib yubormasligi kerak.
class CustomerLocationBuilder extends StatefulWidget {
  const CustomerLocationBuilder({
    super.key,
    required this.phone,
    required this.excludeOrderId,
    required this.builder,
  });

  final String phone;

  /// Joriy buyurtma - uning o'z manzili alohida ishlatiladi, meros
  /// qidiruviga kirmaydi.
  final int excludeOrderId;

  final Widget Function(BuildContext context, PickupLocation? location) builder;

  @override
  State<CustomerLocationBuilder> createState() =>
      _CustomerLocationBuilderState();
}

class _CustomerLocationBuilderState extends State<CustomerLocationBuilder> {
  StreamSubscription<List<Order>>? _sub;
  PickupLocation? _location;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(CustomerLocationBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phone != widget.phone ||
        oldWidget.excludeOrderId != widget.excludeOrderId) {
      _sub?.cancel();
      // Eski mijozning manzili yangi raqam uchun ko'rinib qolmasligi
      // kerak - oqim yangi qiymat berguncha bo'sh turadi.
      _location = null;
      _listen();
    }
  }

  void _listen() {
    // Faqat shu mijozning buyurtmalari so'raladi - butun bazani skanerlash
    // shart emas, Firebase indeks bo'yicha tayyor ro'yxatni qaytaradi.
    _sub = OrderService().streamOrdersByPhone(widget.phone).listen(
      (orders) {
        final found = lastPickupLocationFor(
          orders,
          widget.phone,
          excludeOrderId: widget.excludeOrderId,
        );
        if (found != _location && mounted) {
          setState(() => _location = found);
        }
      },
      // Manzil topilmasligi ekranni buzmasligi kerak - tugma shunchaki
      // ko'rinmaydi, buyurtmaning qolgan qismi ishlayveradi.
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _location);
}
