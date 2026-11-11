import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/payment_math.dart';

final _at = DateTime(2026, 9, 24, 11, 0).millisecondsSinceEpoch;

Order _order({
  String status = 'yetgazildi',
  double total = 100000,
  double discount = 0,
  double paid = 0,
}) {
  return Order.fromMap('1', {
    'customerName': 'Mijoz',
    'customerPhone': '998901234567',
    'createdAt': _at,
    'status': status,
    'totalPrice': total,
    'discountAmount': discount,
    if (status == 'yetgazildi') 'deliveredAt': _at,
    if (paid > 0)
      'payments': {
        'a': {'amount': paid, 'method': 'Naqd pul', 'at': _at},
      },
  });
}

void main() {
  group('qarzni yopish', () {
    test('to\'liq to\'lansa qarz qolmaydi', () {
      final r = applyPayment(order: _order(paid: 60000), amount: 40000);
      expect(r.remaining, 0);
      expect(r.debtAmount, 0);
      expect(r.forgiven, isFalse);
    });

    test('kam to\'lansa qolgani qarz bo\'lib qoladi', () {
      final r = applyPayment(order: _order(paid: 60000), amount: 10000);
      expect(r.remaining, 30000);
      expect(r.debtAmount, 30000);
      expect(r.discountAmount, 0, reason: 'chegirma o\'zgarmasin');
      expect(r.forgiven, isFalse);
    });

    test('kam to\'lanib skidka tanlansa - qarz yopiladi', () {
      final r = applyPayment(
        order: _order(paid: 60000),
        amount: 10000,
        forgiveRemainder: true,
      );
      expect(r.remaining, 30000);
      expect(r.debtAmount, 0, reason: 'qarzdorlardan chiqsin');
      expect(r.discountAmount, 30000, reason: 'farq chegirmaga yoziladi');
      expect(r.forgiven, isTrue);
    });

    test('avvalgi chegirma ustiga qo\'shiladi', () {
      // Narx 100 000, 10 000 chegirma berilgan, 70 000 olingan.
      // To'lanishi kerak: 90 000. Qoldiq: 20 000.
      final r = applyPayment(
        order: _order(discount: 10000, paid: 70000),
        amount: 5000,
        forgiveRemainder: true,
      );
      expect(r.remaining, 15000);
      expect(r.discountAmount, 25000);
      expect(r.debtAmount, 0);
    });

    test('to\'liq to\'langanda skidka tanlovi hech narsani buzmaydi', () {
      final r = applyPayment(
        order: _order(paid: 60000),
        amount: 40000,
        forgiveRemainder: true,
      );
      expect(r.forgiven, isFalse);
      expect(r.debtAmount, 0);
      expect(r.discountAmount, 0);
    });

    test('ortiqcha to\'lansa qarz manfiy bo\'lib ketmaydi', () {
      final r = applyPayment(order: _order(paid: 60000), amount: 90000);
      expect(r.remaining, 0);
      expect(r.debtAmount, 0);
    });
  });

  group('topshirishdan oldingi to\'lov', () {
    test('qoldiq qarz deb yozilmaydi', () {
      final r = applyPayment(
        order: _order(status: 'yuvishda', paid: 0),
        amount: 40000,
      );
      expect(r.delivered, isFalse);
      expect(r.remaining, 60000);
      // `delivered` false bo'lgani uchun xizmat bu qiymatni bazaga
      // yozmaydi - buyurtma qarzdorlarga tushib qolmaydi.
      expect(r.forgiven, isFalse);
    });

    test('kechirish so\'ralsa ham e\'tiborga olinmaydi', () {
      final r = applyPayment(
        order: _order(status: 'yuvishda'),
        amount: 10000,
        forgiveRemainder: true,
      );
      expect(r.forgiven, isFalse);
      expect(r.discountAmount, 0);
    });

    test('xizmat qo\'shilmagan buyurtmaga oldindan to\'lov', () {
      final r = applyPayment(
        order: _order(status: 'olibKelish', total: 0),
        amount: 50000,
      );
      expect(r.remaining, 0);
      expect(r.forgiven, isFalse);
    });
  });

  group('skrinshotdagi holat: narx kasrli, qoldiq "1 so\'m"', () {
    // Narx 3.45 x 4.80 x 10 341 kabi hisoblanib kasr chiqqan: ekranda
    // "171 248", to'langan "171 247", qoldiq "1 so'm".
    const calc = DeliveryCalc(orderTotal: 171247.6, alreadyPaid: 171247);

    test('qoldiq aynan ekrandagidek 1 so\'m', () {
      expect(calc.due, 1);
    });

    test('1 so\'m kiritilsa xatolik chiqmaydi va qoldiq yopiladi', () {
      expect(calc.validate(1), isNull);
      final s = calc.settle(1, asDiscount: false);
      expect(s.amount, 1);
      expect(s.debtAmount, 0);
      expect(s.discountAmount, 0);
    });

    test('2 so\'m kiritilsa "ko\'p" xatoligi chiqadi', () {
      expect(calc.validate(2), isNotNull);
    });

    test('buyurtma modelida ham qoldiq 1 so\'m', () {
      final order = Order.fromMap('1', {
        'createdAt': _at,
        'status': 'yetgazishga_tayyor',
        'totalPrice': 171247.6,
        'payments': {
          'a': {'amount': 171247, 'method': 'Naqd pul', 'at': _at},
        },
      });
      expect(order.payableTotal, 171248);
      expect(order.remainingAmount, 1);
    });
  });

  group('0 so\'m kiritish', () {
    const calc = DeliveryCalc(orderTotal: 100000, alreadyPaid: 40000);

    test('0 ruxsat etiladi', () {
      expect(calc.validate(0), isNull);
    });

    test('0 + Qarz - butun qoldiq qarz bo\'ladi', () {
      final s = calc.settle(0, asDiscount: false);
      expect(s.amount, 0);
      expect(s.debtAmount, 60000);
      expect(s.discountAmount, 0);
    });

    test('0 + Skidka - butun qoldiq kechiriladi', () {
      final s = calc.settle(0, asDiscount: true);
      expect(s.amount, 0);
      expect(s.debtAmount, 0);
      expect(s.discountAmount, 60000);
    });

    test('manfiy summa rad etiladi', () {
      expect(calc.validate(-1), isNotNull);
    });

    test('avvalgi chegirma yo\'qolmaydi', () {
      const withDiscount = DeliveryCalc(
        orderTotal: 100000,
        existingDiscount: 10000,
        alreadyPaid: 40000,
      );
      expect(withDiscount.due, 50000);
      final s = withDiscount.settle(0, asDiscount: true);
      expect(s.discountAmount, 60000, reason: '10 000 + kechirilgan 50 000');
    });

    test('to\'liq to\'langan buyurtma 0 bilan topshiriladi', () {
      const paid = DeliveryCalc(orderTotal: 100000, alreadyPaid: 100000);
      expect(paid.due, 0);
      expect(paid.validate(0), isNull);
      final s = paid.settle(0, asDiscount: false);
      expect(s.debtAmount, 0);
    });

    test('narx noma\'lum bo\'lsa farq hisoblanmaydi', () {
      const unknown = DeliveryCalc(orderTotal: 0);
      expect(unknown.knownTotal, isFalse);
      expect(unknown.shortfall(0), 0);
      expect(unknown.validate(0), isNull);
    });
  });

  group('qarzni 0 so\'m bilan skidka qilish', () {
    test('butun qarz kechiriladi, pul yozilmaydi', () {
      final r = applyPayment(
        order: _order(paid: 60000),
        amount: 0,
        forgiveRemainder: true,
      );
      expect(r.forgiven, isTrue);
      expect(r.debtAmount, 0);
      expect(r.discountAmount, 40000);
    });

    test('skidka tanlanmasa 0 hech narsani o\'zgartirmaydi', () {
      final r = applyPayment(order: _order(paid: 60000), amount: 0);
      expect(r.forgiven, isFalse);
      expect(r.debtAmount, 40000);
    });
  });

  test('bir so\'mdan kam kasr qoldig\'i qarz hisoblanmaydi', () {
    final order = Order.fromMap('1', {
      'createdAt': _at,
      'status': 'yetgazildi',
      'totalPrice': 100000,
      'debtAmount': 0.4,
    });
    expect(order.hasDebt, isFalse);
  });

  group('chekdagi raqamlar mos keladi', () {
    // Chekda "Jami - Qarzdorlik - Chegirma = To'langan" bo'lishi shart.
    test('qarz qoldirilganda', () {
      final order = _order(total: 160000, discount: 10000, paid: 100000);
      final r = applyPayment(order: order, amount: 30000);
      const received = 130000.0; // 100 000 oldin + 30 000 hozir

      expect(r.debtAmount, 20000);
      expect(order.totalPrice - r.debtAmount - r.discountAmount, received);
    });

    test('qoldiq skidka qilinganda', () {
      final order = _order(total: 160000, discount: 10000, paid: 100000);
      final r =
          applyPayment(order: order, amount: 30000, forgiveRemainder: true);
      const received = 130000.0;

      expect(r.debtAmount, 0);
      expect(r.discountAmount, 30000); // 10 000 + kechirilgan 20 000
      expect(order.totalPrice - r.debtAmount - r.discountAmount, received);
    });
  });
}
