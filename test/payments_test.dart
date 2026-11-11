import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/utils/date_utils.dart';
import 'package:gilam_yuvish/utils/delivery_stats.dart';

final _yesterday = DateTime(2026, 9, 23, 15, 0);
final _today = DateTime(2026, 9, 24, 11, 0);

Map<String, Object?> _payment(
  double amount,
  DateTime at, {
  String method = cashPaymentLabel,
  String kind = 'advance',
  String by = 'emp1',
}) =>
    {
      'amount': amount,
      'method': method,
      'at': at.millisecondsSinceEpoch,
      'byEmployeeId': by,
      'byName': 'Xodim',
      'kind': kind,
    };

Order _order(Map<String, Object?> extra) => Order.fromMap('1', {
      'customerName': 'Mijoz',
      'customerPhone': '998901234567',
      'createdAt': _yesterday.millisecondsSinceEpoch,
      'status': 'yuvishda',
      'totalPrice': 100000,
      ...extra,
    });

void main() {
  group('hisob-kitob', () {
    test('qisman to\'lov - qolgan summa to\'g\'ri', () {
      final order = _order({
        'payments': {'a': _payment(40000, _yesterday)},
      });
      expect(order.totalReceived, 40000);
      expect(order.payableTotal, 100000);
      expect(order.remainingAmount, 60000);
      expect(order.overpaidAmount, 0);
    });

    test('chegirma qoldiqdan ayiriladi', () {
      final order = _order({
        'discountAmount': 10000,
        'payments': {'a': _payment(40000, _yesterday)},
      });
      expect(order.payableTotal, 90000);
      expect(order.remainingAmount, 50000);
    });

    test('ortiqcha to\'lov alohida ko\'rsatiladi', () {
      final order = _order({
        'payments': {'a': _payment(120000, _yesterday)},
      });
      expect(order.remainingAmount, 0);
      expect(order.overpaidAmount, 20000);
    });

    test('xizmat qo\'shilmagan buyurtmaga ham oldindan to\'lanadi', () {
      final order = _order({
        'totalPrice': 0,
        'payments': {'a': _payment(50000, _yesterday)},
      });
      expect(order.totalReceived, 50000);
      expect(order.payableTotal, 0);
      expect(order.overpaidAmount, 50000);
    });
  });

  group('eski yozuvlar', () {
    test('paymentAmount to\'lov sifatida o\'qiladi', () {
      final order = _order({
        'status': 'yetgazildi',
        'deliveredAt': _yesterday.millisecondsSinceEpoch,
        'paymentMethod': cashPaymentLabel,
        'paymentAmount': 100000,
      });
      expect(order.hasStoredPayments, isFalse);
      expect(order.totalReceived, 100000);
      expect(order.remainingAmount, 0);
    });

    test('eski qarz to\'lovlari ham qo\'shiladi', () {
      final order = _order({
        'status': 'yetgazildi',
        'deliveredAt': _yesterday.millisecondsSinceEpoch,
        'paymentMethod': cashPaymentLabel,
        'paymentAmount': 60000,
        'debtPayments': {
          'x': {
            'amount': 40000,
            'method': cardPaymentLabel,
            'at': _today.millisecondsSinceEpoch,
            'byEmployeeId': 'emp2',
            'byName': 'Xodim 2',
          },
        },
      });
      expect(order.totalReceived, 100000);
      expect(order.payments.length, 2);
    });

    test('payments bo\'lsa eski maydonlar qayta hisoblanmaydi', () {
      final order = _order({
        'status': 'yetgazildi',
        'deliveredAt': _yesterday.millisecondsSinceEpoch,
        'paymentAmount': 100000,
        'payments': {'a': _payment(100000, _yesterday, kind: 'delivery')},
      });
      expect(order.hasStoredPayments, isTrue);
      expect(order.totalReceived, 100000, reason: 'ikki marta sanalmasin');
    });
  });

  group('daromad sanaga qarab bo\'linadi', () {
    final orders = [
      _order({
        'status': 'yetgazildi',
        'deliveredAt': _today.millisecondsSinceEpoch,
        'payments': {
          // Kecha oldindan olingan
          'a': _payment(40000, _yesterday),
          // Bugun topshirishda olingan
          'b': _payment(60000, _today,
              method: cardPaymentLabel, kind: 'delivery'),
        },
      }),
    ];

    test('kechagi daromadga faqat kechagi pul kiradi', () {
      final income =
          incomeForRange(orders, startOfDay(_yesterday), endOfDay(_yesterday));
      expect(income.cash, 40000);
      expect(income.card, 0);
      expect(income.total, 40000);
    });

    test('bugungi daromadga faqat bugungi pul kiradi', () {
      final income =
          incomeForRange(orders, startOfDay(_today), endOfDay(_today));
      expect(income.cash, 0);
      expect(income.card, 60000);
      expect(income.total, 60000);
    });

    test('ikki kunlik oraliqda hammasi jamlanadi', () {
      final income =
          incomeForRange(orders, startOfDay(_yesterday), endOfDay(_today));
      expect(income.total, 100000);
    });

    test('qarz to\'lovi alohida ham sanaladi', () {
      final withDebt = [
        _order({
          'status': 'yetgazildi',
          'deliveredAt': _yesterday.millisecondsSinceEpoch,
          'payments': {
            'a': _payment(60000, _yesterday, kind: 'delivery'),
            'b': _payment(40000, _today, kind: 'debt'),
          },
        }),
      ];
      final income =
          incomeForRange(withDebt, startOfDay(_today), endOfDay(_today));
      expect(income.total, 40000);
      expect(income.debtPaid, 40000);
    });
  });

  group('xodim qo\'lidagi pul', () {
    test('pulni kim olgan bo\'lsa o\'shanga yoziladi', () {
      final orders = [
        _order({
          'status': 'yetgazildi',
          'deliveredAt': _today.millisecondsSinceEpoch,
          'payments': {
            'a': _payment(40000, _today, by: 'emp1'),
            'b': _payment(60000, _today, by: 'emp2', method: cardPaymentLabel),
          },
        }),
      ];
      final stats =
          deliveryStatsByEmployee(orders, startOfDay(_today), endOfDay(_today));
      expect(stats['emp1']?.cashTotal, 40000);
      expect(stats['emp2']?.cardTotal, 60000);
      // Buyurtma ikki marta sanalmasligi kerak.
      final delivered =
          stats.values.fold<int>(0, (sum, s) => sum + s.deliveredCount);
      expect(delivered, lessThanOrEqualTo(1));
    });
  });
}
