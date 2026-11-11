/// Raqamlar butun ilovada bir xil ko'rinishda yoziladi: minglik xonalar
/// bitta bo'sh joy bilan ajratiladi - `105000` emas, `105 000`.
///
/// Bu faqat ko'rsatish uchun. Saqlash va hisob-kitob doim toza `double`
/// bilan olib boriladi, shu sabab kiritilgan matnni qayta o'qishda
/// [parseAmount] ishlatiladi.
library;

import 'package:flutter/services.dart';

const _groupSeparator = ' ';

/// "105000" -> "105 000", "1234.5" -> "1 234.5".
String groupDigits(String value) {
  if (value.isEmpty) return value;
  final dotIndex = value.indexOf('.');
  final intPart = dotIndex == -1 ? value : value.substring(0, dotIndex);
  final rest = dotIndex == -1 ? '' : value.substring(dotIndex);

  final buffer = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    // Chapdan o'ngga yurganda, oxirigacha qolgan raqamlar soni 3 ga
    // bo'linsa - ajratuvchi qo'yiladi.
    final remaining = intPart.length - i;
    if (i > 0 && remaining % 3 == 0) buffer.write(_groupSeparator);
    buffer.write(intPart[i]);
  }
  return '$buffer$rest';
}

/// Butun son sifatida ko'rsatiladigan summa: `140600` -> `140 600`.
String formatAmount(double value) {
  final rounded = value.round();
  final sign = rounded < 0 ? '-' : '';
  return '$sign${groupDigits(rounded.abs().toString())}';
}

/// Summani "so'm" bilan: `140 600 so'm`.
String fmtSom(double value) => '${formatAmount(value)} so\'m';

/// O'lchov raqami - kasr qismi bo'lsa saqlanadi: `3.1`, `8.06`, `25`.
String fmtNum(double value) {
  final text = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
  return groupDigits(text);
}

/// Foydalanuvchi kiritgan matnni songa aylantiradi.
///
/// Ajratuvchi bo'sh joylar olib tashlanadi, vergul nuqtaga aylantiriladi -
/// ya'ni "105 000" ham, "105000,5" ham to'g'ri o'qiladi.
double parseAmount(String? text) {
  if (text == null) return 0;
  final cleaned = text.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.');
  if (cleaned.isEmpty) return 0;
  // Bir nechta nuqta qolib ketgan bo'lsa - faqat birinchisi hisobga olinadi.
  final firstDot = cleaned.indexOf('.');
  if (firstDot == -1) return double.tryParse(cleaned) ?? 0;
  final normalized = cleaned.substring(0, firstDot + 1) +
      cleaned.substring(firstDot + 1).replaceAll('.', '');
  return double.tryParse(normalized) ?? 0;
}

/// Raqam kiritilayotgan paytda minglik xonalarni ajratib turadi.
///
/// Kursor o'z joyida qoladi: formatlashdan oldin kursorgacha nechta
/// raqam borligi sanaladi, formatlashdan keyin o'sha sanoqqa qaytiladi.
class ThousandsInputFormatter extends TextInputFormatter {
  const ThousandsInputFormatter({this.allowDecimal = true});

  /// false bo'lsa faqat butun son kiritiladi (summalar uchun).
  final bool allowDecimal;

  /// Ajratuvchi bo'sh joy emas, haqiqiy qiymat belgisi (raqam yoki nuqta).
  static bool _isValueChar(String c) => c != _groupSeparator;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;

    // Kursorgacha nechta "mazmunli" belgi bor - shuni eslab qolamiz.
    var valueCharsBeforeCursor = 0;
    final cursor = newValue.selection.end;
    for (var i = 0; i < raw.length && i < cursor; i++) {
      if (_isValueChar(raw[i])) valueCharsBeforeCursor++;
    }

    final cleaned = _clean(raw);
    if (cleaned.isEmpty) return const TextEditingValue();
    final formatted = groupDigits(cleaned);

    var offset = 0;
    var seen = 0;
    while (offset < formatted.length && seen < valueCharsBeforeCursor) {
      if (_isValueChar(formatted[offset])) seen++;
      offset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  String _clean(String input) {
    final buffer = StringBuffer();
    var hasDot = false;
    for (final char in input.split('')) {
      if (_digits.hasMatch(char)) {
        buffer.write(char);
        continue;
      }
      if (!allowDecimal) continue;
      if (char == '.' || char == ',') {
        if (hasDot) continue;
        hasDot = true;
        buffer.write('.');
      }
    }
    return buffer.toString();
  }

  static final _digits = RegExp(r'[0-9]');
}
