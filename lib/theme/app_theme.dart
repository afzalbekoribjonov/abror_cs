import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../layout/desktop_frame.dart' show AdaptivePageTransitionsBuilder;
import 'app_colors.dart';

abstract class AppTheme {
  /// [fontFamily] berilsa Manrope o'rniga o'sha shrift ishlatiladi -
  /// faqat tarmoqsiz muhit (masalan dizayn namunasi) uchun.
  static ThemeData light({String? fontFamily}) =>
      _base(Brightness.light, fontFamily);
  static ThemeData dark({String? fontFamily}) =>
      _base(Brightness.dark, fontFamily);

  static ThemeData _base(Brightness brightness, String? fontFamily) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? AppColors.bgDark : AppColors.bgLight;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final muted =
        isDark ? AppColors.surfaceMutedDark : AppColors.surfaceMutedLight;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textPrimary =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final primary = isDark ? AppColors.primaryLight : AppColors.primary;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: isDark ? AppColors.bgDark : Colors.white,
      primaryContainer:
          AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.10),
      onPrimaryContainer: primary,
      secondary: AppColors.accent,
      onSecondary: Colors.white,
      error: AppColors.danger,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      surfaceContainerHighest: muted,
      outline: border,
      outlineVariant: border,
    );

    final baseTextTheme = fontFamily == null
        ? GoogleFonts.manropeTextTheme()
        : Typography.material2021().black.apply(fontFamily: fontFamily);
    final textTheme = baseTextTheme
        .apply(bodyColor: textPrimary, displayColor: textPrimary)
        .copyWith(
          headlineMedium: baseTextTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: textPrimary,
          ),
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: textPrimary,
          ),
          titleLarge: baseTextTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: textPrimary,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
          titleSmall: baseTextTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
          // Oddiy matn 500 qalinlikda: 400 (Regular) Manrope kompyuter
          // ekranida, ayniqsa brauzerda, xira va ingichka ko'rinardi.
          bodyLarge: baseTextTheme.bodyLarge
              ?.copyWith(color: textPrimary, fontWeight: FontWeight.w500),
          bodyMedium: baseTextTheme.bodyMedium
              ?.copyWith(color: textPrimary, fontWeight: FontWeight.w500),
          bodySmall: baseTextTheme.bodySmall?.copyWith(
            color: textSecondary,
            fontWeight: FontWeight.w500,
            fontSize: 12.5,
            height: 1.35,
          ),
          labelMedium: baseTextTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w600, color: textPrimary),
          labelSmall: baseTextTheme.labelSmall
              ?.copyWith(fontWeight: FontWeight.w600, color: textSecondary),
          labelLarge: baseTextTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.1),
        );

    // Tugma matnlari mavzudagi matn uslubidan meros olmaydi - shrift
    // ularga alohida beriladi, aks holda tugmalar tizim shriftida chiqardi.
    final family = fontFamily ?? GoogleFonts.manrope().fontFamily;
    TextStyle label({double size = 15, FontWeight weight = FontWeight.w700}) =>
        TextStyle(fontFamily: family, fontWeight: weight, fontSize: size);

    final buttonShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 15);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: textTheme,
      fontFamily: family,
      splashFactory: InkSparkle.splashFactory,
      // Desktopda ichki sahifalar o'rtadagi ustunda ochiladi.
      pageTransitionsTheme: AdaptivePageTransitionsBuilder.theme,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        foregroundColor: textPrimary,
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 20),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: muted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.6),
        ),
        hintStyle: TextStyle(color: textSecondary.withValues(alpha: 0.7)),
        prefixIconColor: textSecondary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: buttonPadding,
          textStyle: label(),
          shape: buttonShape,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          padding: buttonPadding,
          textStyle: label(),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: border, width: 1.2),
          padding: buttonPadding,
          textStyle: label(),
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: label(size: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        highlightElevation: 4,
        extendedTextStyle: label(),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        indicatorColor:
            AppColors.primary.withValues(alpha: isDark ? 0.28 : 0.12),
        indicatorShape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color:
                states.contains(WidgetState.selected) ? primary : textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: family,
            fontSize: 11.5,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color:
                states.contains(WidgetState.selected) ? primary : textSecondary,
          ),
        ),
      ),
      tabBarTheme: TabBarTheme(
        labelColor: isDark ? AppColors.bgDark : Colors.white,
        unselectedLabelColor: textSecondary,
        labelStyle: label(size: 13),
        unselectedLabelStyle: label(size: 13, weight: FontWeight.w600),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        labelPadding: const EdgeInsets.symmetric(horizontal: 14),
        indicator: BoxDecoration(
          color: primary,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor:
              AppColors.primary.withValues(alpha: isDark ? 0.28 : 0.12),
          selectedForegroundColor: primary,
          foregroundColor: textSecondary,
          side: BorderSide(color: border),
          textStyle: label(size: 13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: muted,
        labelStyle: TextStyle(
          fontFamily: family,
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? AppColors.primary : null,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.danger,
        textColor: Colors.white,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? AppColors.surfaceMutedDark : AppColors.textPrimaryLight,
        contentTextStyle: TextStyle(
          fontFamily: family,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }
}
