import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/expense.dart';
import 'package:gilam_yuvish/models/order_status.dart';
import 'package:gilam_yuvish/services/expense_service.dart';

int _at(int day, [int hour = 12]) =>
    DateTime(2026, 10, day, hour).millisecondsSinceEpoch;

Expense _expense(String id, {int? spentDay, required int createdDay}) =>
    Expense.fromMap(id, {
      'title': 'Chiqim $id',
      'amount': 10000,
      if (spentDay != null) 'spentAt': _at(spentDay),
      'createdAt': _at(createdDay),
    });

void main() {
  group('chiqimlar davr bo\'yicha', () {
    final start = DateTime(2026, 10, 6);
    final end = DateTime(2026, 10, 6, 23, 59, 59);

    test('ikkala so\'rovga tushgan yozuv bir marta sanaladi', () {
      final e = _expense('a', spentDay: 6, createdDay: 6);
      final list = mergeExpensesInRange([
        {'a': e},
        {'a': e},
      ], start, end);
      expect(list.length, 1);
    });

    test('spentAt maydoni yo\'q eski yozuv tushib qolmaydi', () {
      // Bunday yozuvda sana createdAt dan olinadi va u faqat ikkinchi
      // (createdAt) so'rovga tushadi.
      final legacy = _expense('old', createdDay: 6);
      final list = mergeExpensesInRange([
        const <String, Expense>{},
        {'old': legacy},
      ], start, end);
      expect(list.single.id, 'old');
    });

    test('bugun yozilgan, lekin o\'tgan haftaga tegishli chiqim kirmaydi', () {
      final backdated = _expense('b', spentDay: 1, createdDay: 6);
      final list = mergeExpensesInRange([
        const <String, Expense>{},
        {'b': backdated},
      ], start, end);
      expect(list, isEmpty);
    });

    test('eng yangisi birinchi', () {
      final morning = Expense.fromMap('m', {
        'amount': 1,
        'spentAt': _at(6, 9),
        'createdAt': _at(6, 9),
      });
      final evening = Expense.fromMap('e', {
        'amount': 1,
        'spentAt': _at(6, 18),
        'createdAt': _at(6, 18),
      });
      final list = mergeExpensesInRange([
        {'m': morning, 'e': evening},
      ], start, end);
      expect(list.map((x) => x.id), ['e', 'm']);
    });
  });

  group('kartadagi holat belgisi', () {
    test('har bir holatning qisqa nomi bor va tor ekranga sig\'adi', () {
      for (final status in OrderStatus.values) {
        expect(status.shortLabel, isNotEmpty, reason: status.name);
        // "Yetgazishga tayyor" (18 belgi) telefon raqamini siqib
        // qo'yardi - kartada 11 belgidan oshmasligi kerak.
        expect(status.shortLabel.length, lessThanOrEqualTo(11),
            reason: status.shortLabel);
      }
    });

    test('tayyor buyurtma kartada qisqa "Tayyor" deb chiqadi', () {
      expect(OrderStatus.yetgazishgaTayyor.shortLabel, 'Tayyor');
      expect(OrderStatus.omborxona.shortLabel, 'Omborda');
    });
  });
}
