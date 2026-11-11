import '../models/order.dart';
import '../models/order_status.dart';
import 'money.dart';

/// To'lov qabul qilingandan keyin buyurtmaning pul holati.
class PaymentOutcome {
  const PaymentOutcome({
    required this.delivered,
    required this.remaining,
    required this.debtAmount,
    required this.discountAmount,
    required this.forgiven,
  });

  /// Buyurtma topshirilganmi. Faqat topshirilgandan keyin qoldiq "qarz"
  /// deb yoziladi - undan oldin u baribir topshirishda olinadi.
  final bool delivered;

  /// Shu to'lovdan keyin ham to'lanmay qolgan summa.
  final double remaining;

  /// Bazaga yoziladigan yangi qarz summasi.
  final double debtAmount;

  /// Bazaga yoziladigan yangi chegirma summasi (kechirilgani bilan).
  final double discountAmount;

  /// Qoldiq kechirildimi (skidka qilindimi).
  final bool forgiven;
}

/// Mijozdan [amount] pul olinsa buyurtma qanday holatga o'tishini
/// hisoblaydi.
///
/// Hisob doim to'lovlar ro'yxatidan yuritiladi, saqlangan `debtAmount`
/// dan emas - shunda raqamlar bir-biriga mos bo'lib qoladi:
///
///     narx - chegirma - qarz = olingan pul
///
/// [forgiveRemainder] - qoldiqni kechirish (skidka). U faqat topshirilgan
/// buyurtmada ishlaydi va chegirmaga qo'shilib, qarzni yopadi.
PaymentOutcome applyPayment({
  required Order order,
  required double amount,
  bool forgiveRemainder = false,
}) {
  final delivered = order.status == OrderStatus.yetgazildi;
  final rest = order.payableTotal - (order.totalReceived + som(amount));
  final remaining = rest < 0 ? 0.0 : rest;
  final forgive = forgiveRemainder && delivered && remaining > 0;

  return PaymentOutcome(
    delivered: delivered,
    remaining: remaining,
    debtAmount: forgive ? 0 : remaining,
    discountAmount: forgive
        ? som(order.discountAmount) + remaining
        : som(order.discountAmount),
    forgiven: forgive,
  );
}

/// Topshirishda pul qanday taqsimlangani.
class DeliverySettlement {
  const DeliverySettlement({
    required this.amount,
    required this.debtAmount,
    required this.discountAmount,
  });

  /// Shu paytda olingan pul. 0 bo'lishi mumkin - mijoz oldindan to'lagan
  /// yoki butun summa qarz/skidka qilingan.
  final double amount;

  /// Bazaga yoziladigan qarz.
  final double debtAmount;

  /// Bazaga yoziladigan JAMI chegirma (avvalgisi bilan birga).
  final double discountAmount;
}

/// Topshirishdagi to'lov oynasining hisob-kitobi.
///
/// Oynaning o'zidan ajratilgan - shunda har bir holat (to'liq to'lov,
/// qisman, nol, qoldiq 1 so'm) alohida test bilan tekshiriladi.
///
/// Barcha qiymatlar butun so'mda: ekranda "Qoldiq: 1 so'm" ko'rinsa,
/// 1 so'm kiritish aynan qoldiqni yopadi.
class DeliveryCalc {
  const DeliveryCalc({
    required this.orderTotal,
    this.existingDiscount = 0,
    this.alreadyPaid = 0,
  });

  final double orderTotal;
  final double existingDiscount;
  final double alreadyPaid;

  /// Narx ma'lummi. Xizmatlar hali narxlanmagan bo'lsa farqni
  /// hisoblashning ma'nosi yo'q.
  bool get knownTotal => som(orderTotal) > 0;

  /// Shu safar olinishi kerak bo'lgan summa.
  double get due {
    final value = som(orderTotal) - som(existingDiscount) - som(alreadyPaid);
    return value > 0 ? value : 0;
  }

  /// Kiritilgan summadan keyin yopilmay qolgan qism.
  double shortfall(double entered) {
    if (!knownTotal) return 0;
    final value = due - som(entered);
    return value > 0 ? value : 0;
  }

  /// Xatolik matni yoki null.
  ///
  /// NOL ruxsat etiladi: mijoz hech narsa to'lamasa, butun qoldiq qarz
  /// yoki skidka qilinadi. Ilgari 0 kiritib bo'lmasdi va xodimlar
  /// qarzga yozish uchun 1 so'm "olgan" deb kiritishga majbur edi.
  String? validate(double entered) {
    if (entered < 0) return 'Summani to\'g\'ri kiriting';
    if (knownTotal && som(entered) > due) {
      return 'Summa qolgan qoldiqdan ko\'p bo\'lmasin';
    }
    return null;
  }

  /// Pulni taqsimlaydi. [asDiscount] - yopilmagan qism skidka
  /// qilinadimi (aks holda qarz bo'ladi).
  DeliverySettlement settle(double entered, {required bool asDiscount}) {
    final amount = som(entered);
    final rest = shortfall(amount);
    final discount = asDiscount && rest > 0;
    return DeliverySettlement(
      amount: amount,
      debtAmount: discount ? 0 : rest,
      discountAmount: som(existingDiscount) + (discount ? rest : 0),
    );
  }
}
