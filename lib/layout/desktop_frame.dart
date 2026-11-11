import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_layout.dart';
import 'desktop_nav.dart';
import 'desktop_sidebar.dart';

/// Butun ilovani ekran kengligiga moslab joylashtiradi.
///
/// `MaterialApp.builder` ichida, Navigator'dan YUQORIDA turadi:
///
///  * boshqaruvchi keng ekranda - chapda doimiy [DesktopSidebar], o'ngda
///    sahifalar (yon panel sahifa almashganda ham joyida qoladi);
///  * kirish ekranlari va xodim keng ekranda - o'rtada telefon
///    kengligidagi ustun;
///  * telefonda - hech narsa o'zgarmaydi.
///
/// Ichkaridagi sahifalar ekran enini `MediaQuery` dan o'qiydi, shu sabab
/// unga oyna eni emas, aynan sahifaga ajratilgan en beriladi.
///
/// Navigator daraxtda doim bitta joyda (kalit bilan) turadi: oyna
/// o'lchami o'zgarganda yoki boshqaruvchi kirganda ochiq sahifalar va
/// ularning holati yo'qolmaydi.
class DesktopFrame extends StatelessWidget {
  const DesktopFrame({super.key, required this.child});

  /// Ilova Navigator'i.
  final Widget child;

  static final _contentKey = GlobalKey(debugLabel: 'app-content');

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: DesktopNav.instance,
      builder: (context, _) {
        final media = MediaQuery.of(context);
        final width = media.size.width;
        final attached = DesktopNav.instance.attached;
        final desktop = attached && width >= Breakpoints.desktop;
        final column = !attached && width >= Breakpoints.phoneColumnFrom;

        final contentWidth = desktop
            ? width - Breakpoints.sidebarWidth
            : column
                ? Breakpoints.phoneColumn
                : width;
        final border = BorderSide(color: context.colorBorder);

        return AppLayout(
          mode: desktop ? LayoutMode.desktop : LayoutMode.mobile,
          child: ColoredBox(
            // Ustun atrofidagi bo'sh joy sahifa fonidan biroz to'qroq -
            // ustun chegarasi ko'rinib turadi.
            color: column ? context.colorSurfaceMuted : context.colorBackground,
            child: Row(
              children: [
                if (desktop) const DesktopSidebar(),
                Expanded(
                  child: Center(
                    child: Container(
                      width: column ? contentWidth : double.infinity,
                      clipBehavior: column ? Clip.hardEdge : Clip.none,
                      decoration: BoxDecoration(
                        color: context.colorBackground,
                        border:
                            column ? Border(left: border, right: border) : null,
                      ),
                      child: MediaQuery(
                        data: media.copyWith(
                          size: Size(contentWidth, media.size.height),
                        ),
                        child: KeyedSubtree(key: _contentKey, child: child),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Desktopda ichki sahifani o'rtada, o'qishga qulay enli ustunda
/// ko'rsatadi. Telefonda va ildiz sahifada hech narsa qilmaydi.
///
/// Tuzilishi ikkala holatda bir xil (faqat en o'zgaradi) - oyna
/// kengaytirilganda sahifa qaytadan qurilib, holatini yo'qotmaydi.
class DesktopPageColumn extends StatelessWidget {
  const DesktopPageColumn({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = enabled && media.size.width > Breakpoints.pageMaxWidth
        ? Breakpoints.pageMaxWidth
        : media.size.width;
    return ColoredBox(
      color: context.colorBackground,
      child: Center(
        child: SizedBox(
          width: width,
          child: MediaQuery(
            data: media.copyWith(size: Size(width, media.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Sahifa o'tish animatsiyasi + desktopda ichki sahifalarni ustunga
/// joylash. Mavzuga bir marta ulanadi, shu bilan ilovadagi HAR BIR
/// `MaterialPageRoute` desktopga moslashadi - ekranlarni bittalab
/// o'zgartirish shart emas.
class AdaptivePageTransitionsBuilder extends PageTransitionsBuilder {
  const AdaptivePageTransitionsBuilder(this._inner);

  /// Platformaning odatdagi animatsiyasi.
  final PageTransitionsBuilder _inner;

  static const theme = PageTransitionsTheme(builders: {
    TargetPlatform.android:
        AdaptivePageTransitionsBuilder(ZoomPageTransitionsBuilder()),
    TargetPlatform.fuchsia:
        AdaptivePageTransitionsBuilder(ZoomPageTransitionsBuilder()),
    TargetPlatform.linux:
        AdaptivePageTransitionsBuilder(ZoomPageTransitionsBuilder()),
    TargetPlatform.windows:
        AdaptivePageTransitionsBuilder(ZoomPageTransitionsBuilder()),
    TargetPlatform.iOS:
        AdaptivePageTransitionsBuilder(CupertinoPageTransitionsBuilder()),
    TargetPlatform.macOS:
        AdaptivePageTransitionsBuilder(CupertinoPageTransitionsBuilder()),
  });

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _inner.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      DesktopPageColumn(
        // Ildiz sahifa (ish maydoni) butun enni oladi.
        enabled: AppLayout.isDesktop(context) && !route.isFirst,
        child: child,
      ),
    );
  }
}
