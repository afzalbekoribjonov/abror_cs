import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/branch.dart';
import 'package:gilam_yuvish/models/cash.dart';
import 'package:gilam_yuvish/models/order_payment.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/services/auth_service.dart';

void main() {
  group('filiallar', () {
    test('limit - jami 3 ta', () {
      expect(Branch.limit, 3);
      expect(Branch.slots, ['b1', 'b2', 'b3']);
    });

    test('birinchi bo\'sh joy tanlanadi', () {
      expect(Branch.freeSlot(const []), 'b1');
      expect(
        Branch.freeSlot(const [
          Branch(id: 'b1', name: 'A'),
          Branch(id: 'b3', name: 'C'),
        ]),
        'b2',
      );
      expect(
        Branch.freeSlot(const [
          Branch(id: 'b1', name: 'A'),
          Branch(id: 'b2', name: 'B'),
          Branch(id: 'b3', name: 'C'),
        ]),
        isNull,
      );
    });

    test('to\'xtatilgan holat o\'qiladi va tenglikka ta\'sir qiladi', () {
      final paused =
          Branch.fromMap('b2', {'name': 'Farg\'ona', 'paused': true});
      final active = Branch.fromMap('b2', {'name': 'Farg\'ona'});
      expect(paused.paused, isTrue);
      expect(active.paused, isFalse);
      expect(paused == active, isFalse);
    });

    test('tartib kalit bo\'yicha, nomsiz filialga raqam', () {
      final list = [
        const Branch(id: 'b3', name: 'C'),
        const Branch(id: 'b1', name: ''),
      ]..sort(Branch.compare);
      expect(list.map((b) => b.id), ['b1', 'b3']);
      expect(list.first.displayName, 'Filial 1');
    });
  });

  group('xodim kirishi', () {
    test('telefon qanday yozilmasin - bir xil kalit', () {
      expect(staffLoginKey('+998 90 123 45 67'), '901234567');
      expect(staffLoginKey('998901234567'), '901234567');
      expect(staffLoginKey('901234567'), '901234567');
    });

    test('PIN-dan parol Firebase talabiga mos (kamida 6 belgi)', () {
      expect(staffPassword('1234').length, greaterThanOrEqualTo(6));
      expect(staffPassword('1234'), isNot(staffPassword('1235')));
    });

    test('vakolatlar tengligi tartibga bog\'liq emas', () {
      final a = StaffAccess.fromKeys(['yuvish', 'yangi'],
          permissionKeys: ['discount']);
      final b = StaffAccess.fromKeys(['yangi', 'yuvish'],
          permissionKeys: ['discount']);
      final c = StaffAccess.fromKeys(['yangi']);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });
  });

  group('kassa', () {
    test('qo\'ldagi pul o\'qiladi va butun so\'mga keltiriladi', () {
      final b = CashBalance.fromMap('e1', {
        'cash': 450000.4,
        'card': 120000,
        'name': 'Ali',
      });
      expect(b.cash, 450000);
      expect(b.total, 570000);
      expect(b.hasMoneyInHand, isTrue);
      expect(CashBalance.empty('e2').hasMoneyInHand, isFalse);
    });

    test('topshirish yozuvi', () {
      final h = Handover.fromMap('h1', {
        'employeeId': 'e1',
        'employeeName': 'Ali',
        'cash': 100000,
        'card': 50000,
        'status': 'pending',
        'createdAt': 1,
      });
      expect(h.isPending, isTrue);
      expect(h.total, 150000);
      expect(
          Handover.fromMap('h2', {'status': 'confirmed', 'direct': true})
              .direct,
          isTrue);
    });

    test('to\'lov xodim hisobiga tushganini eslab qoladi', () {
      final p = OrderPayment.fromMap('p1', {
        'amount': 50000,
        'method': 'Naqd pul',
        'toCashbox': true,
      });
      expect(p.toCashbox, isTrue);
      expect(p.toMap()['toCashbox'], isTrue);
      expect(OrderPayment.fromMap('p2', {'amount': 1}).toCashbox, isFalse);
    });
  });
}
