import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Ilova nomi.
const appName = 'Abror | Mobile';

/// Korxona nomi ostidagi izoh (logotipdagi kabi).
const appTagline = 'gilam yuvish korxonasi';

/// "Abror" belgisi - ko'k kvadrat ichida yashil-sariq "A". Ilova ikonkasi
/// ham aynan shu ko'rinishda (qarang: `tool/make_app_icon.dart`).
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.2),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.brandGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        // Ko'k sarlavha ustida ham chegarasi ko'rinib tursin.
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: size >= 64 ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandBlueDark.withValues(alpha: 0.25),
            blurRadius: size * 0.16,
            offset: Offset(0, size * 0.05),
          ),
        ],
      ),
      child: Image.asset(
        'assets/branding/abror_mark.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// To'liq logotip ("A" + "ABROR" + izoh) - faqat ko'k fon ustida
/// (ochilish va kirish ekranlari), chunki yozuvi oq.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.width = 200});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/abror_logo.png',
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: appName,
    );
  }
}

/// Logotip + ilova nomi - qulf ekrani va app bar sarlavhalari uchun.
class AppWordmark extends StatelessWidget {
  const AppWordmark({
    super.key,
    this.markSize = 44,
    this.titleStyle,
    this.subtitle,
    this.subtitleStyle,
  });

  final double markSize;
  final TextStyle? titleStyle;
  final String? subtitle;
  final TextStyle? subtitleStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppMark(size: markSize),
        SizedBox(width: markSize * 0.28),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle ??
                    theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: subtitleStyle ??
                      theme.textTheme.bodySmall?.copyWith(
                        color: context.colorTextSecondary,
                      ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
