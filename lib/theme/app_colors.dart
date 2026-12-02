import 'package:flutter/material.dart';

/// Ilova rang palitrasi - "Abror" logotipiga asoslangan: yorqin ko'k fon
/// ([brandBlue]) va yashil-sariq "A" belgisi ([brandLime]).
///
/// [primary] - aynan logotip ko'ki: oq matn uning ustida yaxshi o'qiladi
/// (kontrast ~5.9). Tungi rejimda to'q fonda o'qilishi uchun ochiqroq tusi
/// ([primaryLight]) ishlatiladi.
///
/// [brandLime] oq fonda o'qilmaydi - u faqat ko'k/to'q fon ustida
/// (sarlavhalar, ochilish ekrani) ishlatiladi. Oq kartalardagi urg'u uchun
/// uning to'qroq tusi - [accent].
abstract class AppColors {
  // Brand
  static const Color brandBlue = Color(0xFF1E4DFF);
  static const Color brandBlueDark = Color(0xFF1236C8);
  static const Color brandLime = Color(0xFFD4FF3A);

  static const Color primary = brandBlue;
  static const Color primaryDark = brandBlueDark;
  static const Color primaryLight = Color(0xFF7F9BFF);

  /// Yashil-sariq urg'u - oq fonda ham ko'rinadigan to'qroq tusi.
  static const Color accent = Color(0xFF6A9600);

  // Neutral - light
  static const Color bgLight = Color(0xFFF3F6FA);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceMutedLight = Color(0xFFEEF2F7);
  static const Color borderLight = Color(0xFFDDE4ED);
  static const Color textPrimaryLight = Color(0xFF0F1B2D);
  // Ikkinchi darajali matn ham aniq o'qilishi kerak (ayniqsa kompyuter
  // ekranida): oq fonda kontrast 7:1 dan yuqori.
  static const Color textSecondaryLight = Color(0xFF475569);

  // Neutral - dark
  static const Color bgDark = Color(0xFF0A111E);
  static const Color surfaceDark = Color(0xFF111A2B);
  static const Color surfaceMutedDark = Color(0xFF18233A);
  static const Color borderDark = Color(0xFF223050);
  static const Color textPrimaryDark = Color(0xFFE7EEF8);
  static const Color textSecondaryDark = Color(0xFFAAB6C8);

  // Ish bosqichlari (ikkala temada ham bir xil, urg'u uchun)
  static const Color statusPickup = Color(0xFFF59E0B); // olib kelish
  static const Color statusReady = Color(0xFF3B82F6); // ishni boshlash
  static const Color statusWashing = Color(0xFF0EA5E9); // yuvishda
  static const Color statusReadyDelivery = Color(0xFF8B5CF6); // qadoqlash
  static const Color statusDelivered = Color(0xFF10B981); // tayyor/topshirildi
  static const Color statusWarehouse = Color(0xFF64748B); // omborxonada

  static const Color danger = Color(0xFFE5484D);
  static const Color warning = Color(0xFFF59E0B);
  static const Color success = Color(0xFF12A150);

  /// Asosiy gradient - sarlavhalar va urg'uli kartalar.
  static const List<Color> brandGradient = [Color(0xFF3A66FF), brandBlue];

  /// Bosh sahifa sarlavhasi uchun chuqurroq gradient.
  static const List<Color> heroGradient = [
    Color(0xFF2B59FF),
    brandBlueDark,
  ];
}

/// Tungi rejimda ham to'g'ri ko'rinishi uchun - "Light" bilan tugaydigan
/// AppColors konstantalarini to'g'ridan-to'g'ri ishlatish o'rniga shu
/// getterlar orqali murojaat qilinadi, ular joriy tema (Brightness) ga qarab
/// mos rangni tanlaydi.
extension AppColorsContext on BuildContext {
  bool get _isDark => Theme.of(this).brightness == Brightness.dark;

  bool get isDarkMode => _isDark;

  Color get colorTextPrimary =>
      _isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
  Color get colorTextSecondary =>
      _isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
  Color get colorSurface =>
      _isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
  Color get colorSurfaceMuted =>
      _isDark ? AppColors.surfaceMutedDark : AppColors.surfaceMutedLight;
  Color get colorBorder =>
      _isDark ? AppColors.borderDark : AppColors.borderLight;
  Color get colorBackground => _isDark ? AppColors.bgDark : AppColors.bgLight;

  /// Kartalarning yumshoq soyasi - tungi rejimda soya ko'rinmaydi, shu
  /// sabab u yerda chegara bilan ajratiladi.
  List<BoxShadow> get softShadow => _isDark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF0F1B2D).withValues(alpha: 0.045),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ];
}
