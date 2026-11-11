import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/models/receipt_settings.dart';
import 'package:gilam_yuvish/utils/receipt.dart';
import 'package:gilam_yuvish/utils/receipt_html.dart';

void main() {
  String html(List<ReceiptPrintLine> lines, {int width = 32, int feed = 0}) =>
      receiptHtml(
        lines,
        width: width,
        paperMm: 58,
        printableMm: 48,
        feedLines: feed,
      );

  test('sahifa o\'lchami qog\'oz eniga teng, hoshiyasiz', () {
    final out = html(const [ReceiptPrintLine('Salom')]);
    expect(out, contains('@page { size: 58.000mm auto; margin: 0; }'));
    // (58 - 48) / 2 = 5 mm har ikki chetda.
    expect(out, contains('5.000mm'));
  });

  test('bir qatordagi belgilar bosiladigan enga aniq sig\'adi', () {
    // 48 mm / (32 belgi * 0.6) = 2.5 mm shrift.
    final out = html(const [ReceiptPrintLine('x')]);
    expect(out, contains('font-size:2.500mm'));
  });

  test('katta qator ikki barobar, baland qator cho\'zilgan', () {
    final out = html(const [
      ReceiptPrintLine('KATTA', scale: ReceiptTextScale.large),
      ReceiptPrintLine('Baland', scale: ReceiptTextScale.tall),
    ]);
    expect(out, contains('font-size:5.000mm'));
    expect(out, contains('scaleY(2.0)'));
  });

  test('matndagi HTML belgilari zararsizlantiriladi', () {
    final out = html(const [
      ReceiptPrintLine('<script>alert("x")</script> & "q"'),
    ]);
    expect(out, isNot(contains('<script>alert')));
    expect(out, contains('&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;'));
    expect(out, contains('&amp;'));
  });

  test('bo\'sh qator ham joy egallaydi, qalin qator qalin', () {
    final out = html(const [
      ReceiptPrintLine(''),
      ReceiptPrintLine('Jami', bold: true),
    ]);
    expect(out, contains('&nbsp;'));
    expect(out, contains('font-weight:700'));
  });

  test('oxirgi bo\'sh joy (qog\'ozni yirtish uchun) qo\'shiladi', () {
    final none = html(const [ReceiptPrintLine('a')]);
    final four = html(const [ReceiptPrintLine('a')], feed: 4);
    expect(none, contains('padding: 2mm 5.000mm 0.000mm'));
    // 4 qator * 2.5 mm * 1.25 = 12.5 mm.
    expect(four, contains('padding: 2mm 5.000mm 12.500mm'));
  });
}
