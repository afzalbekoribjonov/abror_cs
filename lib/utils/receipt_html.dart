import 'receipt.dart';

/// Chek qatorlarini brauzerda chop etiladigan HTML hujjatga aylantiradi.
///
/// Web versiyada Bluetooth printerga to'g'ridan-to'g'ri ulanib bo'lmaydi,
/// shu sabab chek brauzerning chop etish oynasi orqali chiqariladi.
/// Qatorlar telefondagi bilan AYNAN bir xil ([receiptLines] dan), ya'ni
/// qog'ozdagi chek ikkala platformada bir xil ko'rinadi.
///
/// Matn bir xil enli (monospace) shriftda, har bir belgi chek qog'ozining
/// eniga aniq sig'adigan o'lchamda chiqadi:
///
///  * [width]       - bir qatordagi belgilar soni (58 mm - 32, 80 mm - 48);
///  * [printableMm] - qog'ozning bosiladigan eni (58 mm qog'ozda 48 mm,
///    80 mm qog'ozda 72 mm).
String receiptHtml(
  List<ReceiptPrintLine> lines, {
  required int width,
  required double paperMm,
  required double printableMm,
  int feedLines = 0,
  String title = 'Chek',
}) {
  // Monospace shriftda bitta belgi eni shrift o'lchamining 0.6 qismi.
  const charAspect = 0.6;
  const lineHeight = 1.25;
  final fontMm = printableMm / (width * charAspect);
  final side = ((paperMm - printableMm) / 2).clamp(0, paperMm);

  String mm(num value) => '${value.toStringAsFixed(3)}mm';

  final body = StringBuffer();
  for (final line in lines) {
    final w = line.scale.widthScale;
    final h = line.scale.heightScale;
    final text = line.text.isEmpty ? '&nbsp;' : _escape(line.text);
    final style = StringBuffer('font-size:${mm(fontMm * w)};')
      ..write('height:${mm(fontMm * lineHeight * h)};');
    if (line.bold) style.write('font-weight:700;');
    // Bo'yi va eni har xil kattalashgan qator (masalan faqat baland):
    // shrift eniga qarab olinadi, bo'yi esa cho'ziladi.
    final stretch = h == w
        ? ''
        : ' style="display:inline-block;transform:scaleY(${h / w});'
            'transform-origin:left top"';
    body.writeln('<div class="l" style="$style"><span$stretch>$text</span>'
        '</div>');
  }

  return '''
<!DOCTYPE html>
<html lang="uz">
<head>
<meta charset="utf-8">
<title>${_escape(title)}</title>
<style>
  @page { size: ${mm(paperMm)} auto; margin: 0; }
  html, body { margin: 0; padding: 0; background: #fff; }
  body {
    width: ${mm(paperMm)};
    box-sizing: border-box;
    padding: 2mm ${mm(side)} ${mm(fontMm * lineHeight * feedLines)};
    color: #000;
    font-family: "Courier New", Courier, "Liberation Mono", monospace;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }
  .l { white-space: pre; line-height: $lineHeight; overflow: hidden; }
</style>
</head>
<body>
$body</body>
</html>
''';
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
