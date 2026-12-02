import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/expense.dart';
import 'package:gilam_yuvish/models/finance.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/services/expense_service.dart';
import 'package:gilam_yuvish/services/imagekit_service.dart';
import 'package:gilam_yuvish/utils/salary_math.dart';
import 'package:gilam_yuvish/utils/sales_stats.dart';

final _dec = DateTime(2026, 12);
final _nov = DateTime(2026, 11);

/// Oy hisobi: yozuvlar va (ixtiyoriy) yopilish.
EmployeeMonth _month(List<(String type, double amount)> entries,
        {Map<String, Object?>? close}) =>
    EmployeeMonth.fromMap({
      'e': {
        for (var i = 0; i < entries.length; i++)
          'k$i': {
            'type': entries[i].$1,
            'amount': entries[i].$2,
            'at': i,
          },
      },
      if (close != null) 'close': close,
    });

SalarySummary _summary({
  double fixed = 0,
  double ishbay = 0,
  double carryIn = 0,
  EmployeeMonth data = EmployeeMonth.empty,
  DateTime? now,
  DateTime? month,
}) =>
    SalarySummary(
      month: month ?? _nov,
      fixed: fixed,
      ishbay: IshbayBreakdown(wash: ishbay),
      carryIn: carryIn,
      data: data,
      now: now ?? DateTime(2026, 12, 5),
    );

void main() {
  group('oy kaliti va qat\'iy oylik', () {
    test('kalit ikki tomonga', () {
      expect(monthKey(DateTime(2026, 3, 17)), '202603');
      expect(monthFromKey('202603'), DateTime(2026, 3));
      expect(monthFromKey('202613'), isNull);
      expect(monthFromKey('2026-3'), isNull);
    });

    test('qat\'iy oylik o\'rnatilgan oydan boshlab amal qiladi', () {
      final f = FixedSalary.fromMap({'202609': 2000000, '202612': 2500000});
      expect(f.forMonth(DateTime(2026, 8)), 0);
      expect(f.forMonth(DateTime(2026, 9)), 2000000);
      expect(f.forMonth(DateTime(2026, 11)), 2000000);
      expect(f.forMonth(DateTime(2026, 12)), 2500000);
      expect(f.forMonth(DateTime(2027, 4)), 2500000);
    });
  });

  group('oylik hisobi', () {
    test('hisoblangan = qat\'iy + ishbay + bonus + mukofot − jarima', () {
      final s = _summary(
        fixed: 1000000,
        ishbay: 800000,
        data: _month([
          ('bonus', 100000),
          ('reward', 50000),
          ('fine', 30000),
          ('advance', 400000),
        ]),
      );
      expect(s.earned, 1920000);
      expect(s.paid, 400000);
      expect(s.balance, 1520000);
      expect(s.status, SalaryStatus.partial);
    });

    test('to\'liq berilgan oy - "To\'landi"', () {
      final s = _summary(
        fixed: 1000000,
        data: _month([('advance', 300000), ('salary', 700000)]),
      );
      expect(s.balance, 0);
      expect(s.status, SalaryStatus.paid);
    });

    test('ko\'p berilgan - "Qarzdor"', () {
      final s = _summary(
        ishbay: 500000,
        data: _month([('advance', 650000)]),
      );
      expect(s.balance, -150000);
      expect(s.isDebt, isTrue);
      expect(s.status, SalaryStatus.debt);
    });

    test('joriy oy - "Joriy oy"', () {
      final s = _summary(
        month: _dec,
        ishbay: 300000,
        now: DateTime(2026, 12, 10),
      );
      expect(s.isRunning, isTrue);
      expect(s.status, SalaryStatus.current);
    });

    test('tugagan, berilmagan va bo\'sh oylar', () {
      expect(_summary(ishbay: 300000).status, SalaryStatus.unpaid);
      expect(_summary().status, SalaryStatus.none);
    });

    test('qoldiq faqat yopilgan oydan o\'tadi', () {
      final open = _month([('advance', 200000)]);
      expect(carryFrom(open), 0);

      // Yopilgan: 1 000 000 hisoblangan, 1 200 000 berilgan - 200 000 qarz.
      final closed = _month(
        [('advance', 500000), ('salary', 700000)],
        close: {'fixed': 0, 'ishbay': 1000000, 'carryIn': 0, 'at': 1},
      );
      expect(carryFrom(closed), -200000);

      final next = _summary(month: _dec, ishbay: 600000, carryIn: -200000);
      expect(next.balance, 400000);
    });

    test('yopilgan oy saqlangan hisobdan o\'qiladi', () {
      final data = _month(
        [('salary', 900000)],
        close: {'fixed': 500000, 'ishbay': 400000, 'carryIn': 0, 'at': 1},
      );
      final s = salarySummaryFor(
        month: _nov,
        data: data,
        previous: EmployeeMonth.empty,
        fixed: FixedSalary.fromMap({'202601': 999999}),
        // Jonli hisob boshqacha bo'lsa ham - yopilgandagi qiymat.
        ishbay: const IshbayBreakdown(wash: 123),
        now: DateTime(2026, 12, 5),
      );
      expect(s.fixed, 500000);
      expect(s.ishbay.total, 400000);
      expect(s.balance, 0);
      expect(s.status, SalaryStatus.paid);
    });

    test('noma\'lum yozuv turi e\'tiborga olinmaydi', () {
      final m = EmployeeMonth.fromMap({
        'e': {
          'a': {'type': 'bonus', 'amount': 1000, 'at': 1},
          'b': {'type': 'nimadir', 'amount': 5000, 'at': 2},
          'c': 'buzuq',
        },
      });
      expect(m.entries.length, 1);
      expect(m.sumOf(SalaryEntryType.bonus), 1000);
    });
  });

  group('chiqimlar', () {
    test('eski yozuv - tasdiqlangan, kassaga ta\'sirsiz, "Boshqa"', () {
      final e = Expense.fromMap('x', {
        'title': 'Kimyo',
        'amount': 50000,
        'spentAt': 1,
      });
      expect(e.isApproved, isTrue);
      expect(e.source, ExpenseSource.outside);
      expect(e.applied, isFalse);
      expect(categoryOf(e, const []).isOther, isTrue);
    });

    test('o\'chirilgan kategoriya chiqimi "Boshqa"ga tushadi', () {
      const kimyo = ExpenseCategory(id: 'c1', name: 'Kimyo');
      final known = Expense.fromMap('a', {
        'title': '',
        'amount': 1,
        'spentAt': 1,
        'categoryId': 'c1',
      });
      final orphan = Expense.fromMap('b', {
        'title': '',
        'amount': 1,
        'spentAt': 1,
        'categoryId': 'yo\'q',
      });
      expect(categoryOf(known, [kimyo]).id, 'c1');
      expect(categoryOf(orphan, [kimyo]).isOther, isTrue);
    });

    test('hisobotga faqat tasdiqlanganlar kiradi', () {
      final list = [
        Expense.fromMap('a', {'title': '', 'amount': 100, 'spentAt': 1}),
        Expense.fromMap('b', {
          'title': '',
          'amount': 40,
          'spentAt': 1,
          'status': 'pending',
        }),
        Expense.fromMap('c', {
          'title': '',
          'amount': 7,
          'spentAt': 1,
          'status': 'rejected',
        }),
      ];
      expect(approvedExpenseTotal(list), 100);
    });

    test('bir yo\'ldagi ikki increment bittaga qo\'shiladi', () {
      final merged = mergeIncrements(
        {'k/cash': ServerValue.increment(500), 'log/1': 'a'},
        {'k/cash': ServerValue.increment(-200), 'log/2': 'b'},
      );
      expect(merged['k/cash'], ServerValue.increment(300));
      expect(merged.keys, containsAll(['log/1', 'log/2']));
    });
  });

  group('savdo', () {
    Order order(int id,
            {required int createdAt, int? arrivedAt, String? status}) =>
        Order.fromMap('$id', {
          'status': status ?? 'yuvishda',
          if (status == 'olib_kelish') 'deliveryType': 'olib_kelish',
          'createdAt': createdAt,
          if (arrivedAt != null) 'arrivedAt': arrivedAt,
          'items': {
            '1': {
              'productName': 'Gilam',
              'status': 'yuvilmoqda',
              'unit': 'm2',
              'quantity': 10.0,
              'hajm': '10 m²',
              'price': 150000,
            },
          },
        });

    test('yangi zakaz - yaratilgan kun, savdo - sexga kelgan kun', () {
      final day = DateTime(2026, 12, 2);
      final start = day;
      final end = DateTime(2026, 12, 2, 23, 59, 59, 999);
      final today = DateTime(2026, 12, 2, 10).millisecondsSinceEpoch;
      final yesterday = DateTime(2026, 12, 1, 10).millisecondsSinceEpoch;
      final s = salesSummaryOf([
        // Bugun yaratilgan va keldi.
        order(1, createdAt: today, arrivedAt: today),
        // Kecha yaratilgan (olib kelish), bugun keldi.
        order(2, createdAt: yesterday, arrivedAt: today),
        // Bugun yaratilgan, hali olib kelinmagan.
        order(3, createdAt: today, status: 'olib_kelish'),
      ], start, end);
      expect(s.newOrders.map((o) => o.id), unorderedEquals([1, 3]));
      expect(s.arrived.map((o) => o.id), unorderedEquals([1, 2]));
      expect(s.total, 300000);
    });
  });

  group('ImageKit', () {
    test('imzo: HMAC-SHA1(kalit, token + muddat)', () {
      const key = 'private_test';
      final sig = ImageKitService.signature('abc123', 1700000000, key: key);
      final expected = Hmac(sha1, utf8.encode(key))
          .convert(utf8.encode('abc1231700000000'))
          .toString();
      expect(sig, expected);
      expect(sig.length, 40);
    });

    test('kichraytirilgan rasm manzili', () {
      expect(imageKitThumb('https://ik.imagekit.io/x/a.jpg'),
          startsWith('https://ik.imagekit.io/x/a.jpg?tr=w-360'));
      // Allaqachon parametrli manzilga tegilmaydi.
      expect(imageKitThumb('https://ik.imagekit.io/x/a.jpg?v=1'),
          'https://ik.imagekit.io/x/a.jpg?v=1');
    });
  });
}
