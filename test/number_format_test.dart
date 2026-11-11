import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/utils/number_format.dart';

TextEditingValue _type(String text, {int? cursor}) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor ?? text.length),
    );

void main() {
  group('groupDigits', () {
    test('minglik xonalarni ajratadi', () {
      expect(groupDigits('0'), '0');
      expect(groupDigits('105'), '105');
      expect(groupDigits('1050'), '1 050');
      expect(groupDigits('105000'), '105 000');
      expect(groupDigits('1234567'), '1 234 567');
    });

    test('kasr qismini tegmaydi', () {
      expect(groupDigits('1234.56'), '1 234.56');
      expect(groupDigits('3.1'), '3.1');
      expect(groupDigits('.5'), '.5');
    });
  });

  group('formatAmount / fmtSom', () {
    test('butun songa yaxlitlaydi', () {
      expect(formatAmount(140600), '140 600');
      expect(formatAmount(80600.4), '80 600');
      expect(formatAmount(0), '0');
      expect(formatAmount(-5000), '-5 000');
      expect(fmtSom(105000), "105 000 so'm");
    });
  });

  group('parseAmount', () {
    test('ajratuvchini olib tashlaydi', () {
      expect(parseAmount('105 000'), 105000);
      expect(parseAmount('140 600'), 140600);
      expect(parseAmount('3,5'), 3.5);
      expect(parseAmount('3.5'), 3.5);
      expect(parseAmount(''), 0);
      expect(parseAmount(null), 0);
      expect(parseAmount("12 000 so'm"), 12000);
    });

    test('formatlangan matnni qaytadan o\'qiy oladi', () {
      for (final value in [0.0, 5.0, 999.0, 1000.0, 105000.0, 1234567.0]) {
        expect(parseAmount(formatAmount(value)), value, reason: '$value');
      }
    });
  });

  group('ThousandsInputFormatter', () {
    const formatter = ThousandsInputFormatter();

    test('yozilayotganda ajratadi', () {
      expect(formatter.formatEditUpdate(_type('10500'), _type('105000')).text,
          '105 000');
      expect(formatter.formatEditUpdate(_type('105'), _type('1050')).text,
          '1 050');
    });

    test('kursor raqamdan keyin qoladi', () {
      final result =
          formatter.formatEditUpdate(_type('10500'), _type('105000'));
      expect(result.selection.baseOffset, result.text.length);
    });

    test('o\'rtaga raqam qo\'shilganda kursor joyida qoladi', () {
      // "105 000" ichida 3-raqamdan keyin "9" yozildi -> "1059 000" xom matn
      final result = formatter.formatEditUpdate(
        _type('105 000'),
        _type('1059 000', cursor: 4),
      );
      expect(result.text, '1 059 000');
      // Kursor kiritilgan "9" dan keyin turishi kerak.
      expect(result.text.substring(0, result.selection.baseOffset), '1 059');
    });

    test('bo\'sh matn bo\'sh qoladi', () {
      expect(formatter.formatEditUpdate(_type('1'), _type('')).text, '');
    });

    test('harflarni qabul qilmaydi', () {
      expect(
          formatter.formatEditUpdate(_type('105'), _type('105a')).text, '105');
    });

    test('faqat bitta kasr belgisi qoladi', () {
      expect(formatter.formatEditUpdate(_type('3.1'), _type('3.1.5')).text,
          '3.15');
    });
  });
}
