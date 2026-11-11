import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Boshqaruv bo'limlari marshrutlarining umumiy old qo'shimchasi
/// (masalan `admin/cash`). Yon panel faol bo'limni shundan aniqlaydi.
const adminRoutePrefix = 'admin/';

/// Yon paneldagi ish bo'limi (pastki menyuning desktopdagi ko'rinishi).
@immutable
class DesktopTab {
  const DesktopTab({required this.label, required this.icon, this.badge = 0});

  final String label;
  final IconData icon;
  final int badge;

  @override
  bool operator ==(Object other) =>
      other is DesktopTab &&
      other.label == label &&
      other.icon == icon &&
      other.badge == badge;

  @override
  int get hashCode => Object.hash(label, icon, badge);
}

/// Desktop yon panelining holati.
///
/// Yon panel Navigator'dan TASHQARIDA turadi (shunda u sahifalar
/// almashganda ham joyida qoladi), ish maydoni (`HomeShell`) esa
/// ichkarida. Ular shu obyekt orqali bog'lanadi:
///
///  * `HomeShell` boshqaruvchi kirganda o'zini [bind] qiladi - bo'limlar,
///    ulardagi sonlar va tanlangan bo'limni yetkazadi;
///  * yon panel shularni chizadi va bosilganda [selectTab] ni chaqiradi;
///  * [observer] ochiq sahifalarni kuzatadi - qaysi bo'lim faolligi va
///    ustida dialog ochiq-yo'qligi shundan ma'lum.
///
/// O'zgarishlar tinglovchilarga kadr tugagach yetkaziladi: [bind] odatda
/// `build()` ichidan chaqiriladi, u yerda boshqa vidjetni to'g'ridan-
/// to'g'ri qayta chizdirib bo'lmaydi.
class DesktopNav extends ChangeNotifier {
  DesktopNav._();

  static final instance = DesktopNav._();

  Object? _owner;
  ({String id, String name})? _user;
  String _branchName = '';
  List<DesktopTab> _tabs = const [];
  int _tabIndex = 0;
  ValueChanged<int>? _onSelectTab;
  final _badges = <String, int>{};
  final _routes = <Route<dynamic>>[];

  /// Boshqaruvchining ish maydoni ochiqmi.
  bool get attached => _owner != null;

  ({String id, String name})? get user => _user;
  String get branchName => _branchName;
  List<DesktopTab> get tabs => _tabs;
  int get tabIndex => _tabIndex;

  /// Bo'lim yonidagi son (masalan kassaga topshirish so'rovlari).
  int badgeOf(String id) => _badges[id] ?? 0;

  /// Hozir ochiq turgan boshqaruv bo'limi; ish bo'limlaridan biri
  /// ko'rinib turgan bo'lsa null.
  String? get activePageId {
    for (final route in _routes.reversed) {
      final name = route.settings.name;
      if (name != null && name.startsWith(adminRoutePrefix)) {
        return name.substring(adminRoutePrefix.length);
      }
    }
    return null;
  }

  /// Ildiz sahifadan boshqa biror sahifa ochiqmi.
  bool get hasPushedPage => _routes.length > 1;

  /// Ustida dialog yoki pastdan chiqadigan oyna ochiqmi - shu paytda
  /// yon panel bosilmaydi (aks holda to'ldirilayotgan forma yopilib
  /// ketardi).
  bool get modalOpen => _routes.isNotEmpty && _routes.last is PopupRoute;

  late final NavigatorObserver observer = _RouteTracker(this);

  void bind(
    Object owner, {
    required ({String id, String name}) user,
    required String branchName,
    required List<DesktopTab> tabs,
    required int tabIndex,
    required ValueChanged<int> onSelectTab,
    Map<String, int> badges = const {},
  }) {
    final changed = _owner != owner ||
        _user != user ||
        _branchName != branchName ||
        _tabIndex != tabIndex ||
        !listEquals(_tabs, tabs) ||
        badges.entries.any((e) => _badges[e.key] != e.value);
    _owner = owner;
    _user = user;
    _branchName = branchName;
    _tabs = tabs;
    _tabIndex = tabIndex;
    _onSelectTab = onSelectTab;
    _badges.addAll(badges);
    if (changed) _notifyLater();
  }

  /// Ish maydoni yopilganda (chiqish yoki filial almashganda).
  void unbind(Object owner) {
    // Filial almashganda yangi maydon eskisi yopilishidan OLDIN bog'lanadi.
    if (_owner != owner) return;
    _owner = null;
    _user = null;
    _tabs = const [];
    _onSelectTab = null;
    _badges.clear();
    _notifyLater();
  }

  void setBadge(String id, int count) {
    if (badgeOf(id) == count) return;
    _badges[id] = count;
    _notifyLater();
  }

  void selectTab(int index) => _onSelectTab?.call(index);

  bool _notifyQueued = false;

  void _notifyLater() {
    if (_notifyQueued) return;
    _notifyQueued = true;
    scheduleMicrotask(() {
      _notifyQueued = false;
      notifyListeners();
    });
  }
}

class _RouteTracker extends NavigatorObserver {
  _RouteTracker(this._nav);

  final DesktopNav _nav;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _nav._routes.add(route);
    _nav._notifyLater();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _nav._routes.remove(route);
    _nav._notifyLater();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _nav._routes.remove(route);
    _nav._notifyLater();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _nav._routes.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) {
      _nav._routes[index] = newRoute;
    } else if (newRoute != null) {
      _nav._routes.add(newRoute);
    }
    _nav._notifyLater();
  }
}
