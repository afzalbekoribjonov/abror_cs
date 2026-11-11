import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/cash.dart';
import 'package:gilam_yuvish/models/order.dart';
import 'package:gilam_yuvish/models/staff_access.dart';
import 'package:gilam_yuvish/theme/app_colors.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';
import 'package:gilam_yuvish/widgets/bulk_selection.dart';
import 'package:gilam_yuvish/widgets/cash_widgets.dart';
import 'package:gilam_yuvish/widgets/count_banner.dart';
import 'package:gilam_yuvish/widgets/employee_app_bar_title.dart';
import 'package:gilam_yuvish/widgets/order_money_line.dart';
import 'package:gilam_yuvish/widgets/partial_delivery_sheet.dart';
import 'package:gilam_yuvish/widgets/payment_dialog.dart';
import 'package:gilam_yuvish/widgets/return_order_sheet.dart';
import 'package:gilam_yuvish/widgets/shortfall_picker.dart';
import 'package:gilam_yuvish/widgets/stat_tile.dart';
import 'package:gilam_yuvish/widgets/take_payment_sheet.dart';
import 'package:gilam_yuvish/widgets/ui_kit.dart';

/// Umumiy vidjetlar eng og'ir holatda: tor telefon (320 dp), katta shrift
/// (x1.3), juda katta summalar va uzun nomlar. Test shriftida har bir
/// harf to'liq kvadrat - haqiqiy shriftdan kengroq, ya'ni bu yerda sig'sa
/// telefonda ham sig'adi. Biror narsa sig'may qolsa Flutter xato beradi.

const _bigName = 'Abdurahmonov Abdulazizxon Muhammadqodirovich';

Order _hugeOrder({String status = 'yetgazishga_tayyor'}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  Map<String, Object?> item(String key, String status) => {
        'itemId': '987654/$key',
        'productName': 'Gilam juda uzun nomli maxsus xizmat turi',
        'hajm': '13.45×14.80 m (199.06 m²)',
        'price': 41152345,
        'status': status,
        'unit': 'm2',
        'quantity': 199.06,
        'washStartedAt': now,
      };
  return Order.fromMap('987654', {
    'customerName': _bigName,
    'customerPhone': '998901234567',
    'address': 'Chilonzor tumani, 19-kvartal, 45-uy, 112-xonadon',
    'status': status,
    'createdAt': now,
    'totalPrice': 123457035,
    'discountAmount': 1234567,
    'items': {
      '1': item('1', 'tayyor'),
      '2': item('2', 'tayyor'),
      '3': item('3', 'tayyor'),
    },
    'payments': {
      'p1': {
        'amount': 23456789,
        'method': 'Naqd pul',
        'at': now,
        'byEmployeeId': 'e1',
        'byName': _bigName,
      },
      'p2': {
        'amount': 12345678,
        'method': 'Karta',
        'at': now,
        'byEmployeeId': 'e1',
        'byName': _bigName,
      },
    },
  });
}

final _handover = Handover.fromMap('h1', {
  'employeeId': 'e1',
  'employeeName': _bigName,
  'cash': 123456789,
  'card': 98765432,
  'status': 'pending',
  'createdAt': DateTime.now().millisecondsSinceEpoch,
  'note': 'Kechagi va bugungi barcha naqd pul, karta orqali olinganlari ham',
});

Widget _app(Widget home, double scale) => MaterialApp(
      theme: AppTheme.light(fontFamily: 'Roboto'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

Future<void> _setScreen(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Pastdan ochiladigan oynani haqiqiy holatda ochadi.
Future<void> _openSheet(
    WidgetTester tester, double scale, WidgetBuilder sheet) async {
  await tester.pumpWidget(_app(
    Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: sheet,
            ),
            child: const Text('ochish'),
          ),
        ),
      ),
    ),
    scale,
  ));
  await tester.tap(find.text('ochish'));
  await tester.pumpAndSettle();
}

void main() {
  for (final (width, scale) in [(320.0, 1.3), (360.0, 1.0), (360.0, 1.15)]) {
    final tag = '${width.toInt()} dp, x$scale';

    testWidgets('kassa vidjetlari sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      await tester.pumpWidget(_app(
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HandoverRequestCard(
                handover: _handover,
                onConfirm: () {},
                onReject: () {},
              ),
              const SizedBox(height: 10),
              HandoverTile(handover: _handover, showEmployee: true),
              const SizedBox(height: 10),
              const CashSplit(cash: 123456789, card: 98765432),
            ],
          ),
        ),
        scale,
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('umumiy bo\'laklar sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      await tester.pumpWidget(_app(
        Scaffold(
          appBar: AppBar(
            title: const EmployeeAppBarTitle(
              title: 'Qadoqlash',
              employeeName: _bigName,
              access: StaffAccess(isAdmin: false, sections: {}),
              icon: Icons.inventory_2_rounded,
            ),
            actions: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.search)),
              IconButton(onPressed: () {}, icon: const Icon(Icons.checklist)),
              IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert)),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                const CountBanner(count: 12345),
                const SizedBox(width: 8),
                const Flexible(
                  child: Pill(
                    label: '1234.5 m² · 56 dona · 789 kg · 12 metr',
                    color: AppColors.statusWashing,
                    icon: Icons.water_drop,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              NavGroup(children: [
                NavRow(
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.warning,
                  title: 'Qarzdorlar ro\'yxati va to\'lovlar',
                  subtitle: '1234 ta buyurtma',
                  value: '123 456 789 so\'m',
                  onTap: () {},
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: const [
                Expanded(
                  child: StatTile(
                    icon: Icons.payments,
                    color: AppColors.success,
                    value: '123 456 789 so\'m',
                    label: 'Bugungi naqd tushum',
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    icon: Icons.credit_card,
                    color: AppColors.primary,
                    value: '98 765 432 so\'m',
                    label: 'Karta orqali tushum',
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    OrderMoneyLine(order: _hugeOrder()),
                    OrderMoneyLine(order: _hugeOrder(), detailed: true),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              ShortfallPicker(
                shortfall: 123456789,
                kind: ShortfallKind.debt,
                allowDiscount: true,
                onChanged: (_) {},
              ),
            ],
          ),
          bottomNavigationBar: BulkActionBar(
            count: 1234,
            actionLabel: 'Qadoqlashga o\'tkazish',
            actionIcon: Icons.inventory_2_rounded,
            busy: false,
            onClose: () {},
            onApply: () {},
          ),
        ),
        scale,
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('topshirish oynasi sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      await _openSheet(
        tester,
        scale,
        (_) => const PaymentDialog(
          orderTotal: 123457035,
          allowDiscount: true,
          alreadyPaid: 35802467,
          existingDiscount: 1234567,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('to\'lov oynasi sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      await _openSheet(
        tester,
        scale,
        (_) => TakePaymentSheet(order: _hugeOrder(), allowDiscount: true),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('qisman topshirish oynasi sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      final order = _hugeOrder();
      await _openSheet(
        tester,
        scale,
        (_) => PartialDeliverySheet(order: order, items: order.items),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('qaytarish oynasi sig\'adi ($tag)', (tester) async {
      await _setScreen(tester, width);
      final order = _hugeOrder(status: 'yetgazildi');
      await _openSheet(tester, scale, (_) => ReturnOrderSheet(order: order));
      expect(tester.takeException(), isNull);
    });
  }
}
