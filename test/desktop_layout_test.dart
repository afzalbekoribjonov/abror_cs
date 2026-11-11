import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gilam_yuvish/layout/adaptive_card_list.dart';
import 'package:gilam_yuvish/layout/app_layout.dart';
import 'package:gilam_yuvish/layout/desktop_frame.dart';
import 'package:gilam_yuvish/layout/desktop_nav.dart';
import 'package:gilam_yuvish/layout/desktop_sidebar.dart';
import 'package:gilam_yuvish/theme/app_theme.dart';

const _tabs = [
  DesktopTab(label: 'Asosiy', icon: Icons.space_dashboard_rounded),
  DesktopTab(label: 'Yangi', icon: Icons.note_add_rounded),
];

void _bind(Object owner, {int tabIndex = 0, ValueChanged<int>? onSelect}) {
  DesktopNav.instance.bind(
    owner,
    user: (id: 'a1', name: 'direktor'),
    branchName: 'Markaziy',
    tabs: _tabs,
    tabIndex: tabIndex,
    onSelectTab: onSelect ?? (_) {},
  );
}

/// Ramka ichida sahifa qanday enni ko'rishini va qaysi rejimdaligini
/// yozib oladi.
class _Probe extends StatelessWidget {
  const _Probe(this.onBuild);

  final void Function(double width, LayoutMode mode) onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild(MediaQuery.sizeOf(context).width, AppLayout.of(context));
    return const SizedBox.expand();
  }
}

Future<({double width, LayoutMode mode})> _pumpFrame(
    WidgetTester tester, double screenWidth) async {
  tester.view.physicalSize = Size(screenWidth, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var seen = (width: 0.0, mode: LayoutMode.mobile);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(fontFamily: 'Roboto'),
    navigatorKey: appNavigatorKey,
    navigatorObservers: [DesktopNav.instance.observer],
    builder: (context, child) => DesktopFrame(child: child!),
    home: _Probe((w, m) => seen = (width: w, mode: m)),
  ));
  await tester.pump();
  return seen;
}

void main() {
  group('AdaptiveCardList ustunlari', () {
    test('telefonda doim bitta ustun', () {
      expect(AdaptiveCardList.columnsFor(1800, desktop: false), 1);
    });

    test('desktopda en bo\'yicha, ko\'pi bilan uchta', () {
      expect(AdaptiveCardList.columnsFor(600, desktop: true), 1);
      expect(AdaptiveCardList.columnsFor(900, desktop: true), 2);
      expect(AdaptiveCardList.columnsFor(1300, desktop: true), 3);
      expect(AdaptiveCardList.columnsFor(3000, desktop: true), 3);
    });

    testWidgets('kartalar qatorlarga to\'g\'ri taqsimlanadi', (tester) async {
      tester.view.physicalSize = const Size(1300, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: AppLayout(
          mode: LayoutMode.desktop,
          child: Scaffold(
            body: AdaptiveCardList(
              header: const Text('sarlavha'),
              itemCount: 7,
              itemBuilder: (_, i) => Text('karta $i'),
            ),
          ),
        ),
      ));
      // 7 ta karta 3 ustunda: hammasi bor, ortiqchasi yo'q.
      for (var i = 0; i < 7; i++) {
        expect(find.text('karta $i'), findsOneWidget);
      }
      expect(find.text('karta 7'), findsNothing);
      expect(find.text('sarlavha'), findsOneWidget);
      // Bir qatordagi kartalar yonma-yon.
      final y0 = tester.getTopLeft(find.text('karta 0')).dy;
      expect(tester.getTopLeft(find.text('karta 2')).dy, y0);
      expect(tester.getTopLeft(find.text('karta 3')).dy, greaterThan(y0));
    });
  });

  group('DesktopNav', () {
    test('filial almashganda eski maydon yangisini o\'chirib yubormaydi', () {
      final oldShell = Object();
      final newShell = Object();
      _bind(oldShell);
      _bind(newShell);
      DesktopNav.instance.unbind(oldShell);
      expect(DesktopNav.instance.attached, isTrue);
      DesktopNav.instance.unbind(newShell);
      expect(DesktopNav.instance.attached, isFalse);
    });

    test('yon paneldagi bo\'lim tanlovi ish maydoniga yetib boradi', () {
      final owner = Object();
      int? selected;
      _bind(owner, onSelect: (i) => selected = i);
      DesktopNav.instance.selectTab(1);
      expect(selected, 1);
      DesktopNav.instance.unbind(owner);
    });

    test('chiqqandan keyin bo\'lim sonlari tozalanadi', () {
      final owner = Object();
      _bind(owner);
      DesktopNav.instance.setBadge('cash', 3);
      expect(DesktopNav.instance.badgeOf('cash'), 3);
      DesktopNav.instance.unbind(owner);
      expect(DesktopNav.instance.badgeOf('cash'), 0);
    });
  });

  group('DesktopFrame', () {
    testWidgets('boshqaruvchi keng ekranda: yon panel + qolgan en',
        (tester) async {
      final owner = Object();
      _bind(owner);
      addTearDown(() => DesktopNav.instance.unbind(owner));
      final seen = await _pumpFrame(tester, 1400);
      expect(find.byType(DesktopSidebar), findsOneWidget);
      expect(seen.mode, LayoutMode.desktop);
      expect(seen.width, 1400 - Breakpoints.sidebarWidth);
      expect(tester.takeException(), isNull);
    });

    testWidgets('boshqaruvchi tor oynada: telefon ko\'rinishi', (tester) async {
      final owner = Object();
      _bind(owner);
      addTearDown(() => DesktopNav.instance.unbind(owner));
      final seen = await _pumpFrame(tester, 900);
      expect(find.byType(DesktopSidebar), findsNothing);
      expect(seen.mode, LayoutMode.mobile);
      expect(seen.width, 900);
    });

    testWidgets('kirish ekrani / xodim keng ekranda: o\'rtadagi ustun',
        (tester) async {
      final seen = await _pumpFrame(tester, 1400);
      expect(find.byType(DesktopSidebar), findsNothing);
      expect(seen.mode, LayoutMode.mobile);
      expect(seen.width, Breakpoints.phoneColumn);
    });

    testWidgets('telefonda hech narsa o\'zgarmaydi', (tester) async {
      final seen = await _pumpFrame(tester, 390);
      expect(seen.width, 390);
      expect(seen.mode, LayoutMode.mobile);
    });

    testWidgets('ichki sahifa desktopda o\'rtadagi ustunda ochiladi',
        (tester) async {
      final owner = Object();
      _bind(owner);
      addTearDown(() => DesktopNav.instance.unbind(owner));
      await _pumpFrame(tester, 1600);
      double? pageWidth;
      appNavigatorKey.currentState!.push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '${adminRoutePrefix}cash'),
        builder: (_) => _Probe((w, _) => pageWidth = w),
      ));
      await tester.pumpAndSettle();
      expect(pageWidth, Breakpoints.pageMaxWidth);
      // Yon panel ochiq bo'limni biladi.
      expect(DesktopNav.instance.activePageId, 'cash');
      appNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(DesktopNav.instance.activePageId, isNull);
    });
  });
}
