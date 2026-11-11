import 'package:flutter/material.dart';

import '../branding/logo.dart';
import '../models/staff_access.dart';
import '../screens/admin/admin_destinations.dart';
import '../screens/new_order/new_order_screen.dart';
import '../theme/app_colors.dart';
import '../utils/offline_write.dart' show appMessengerKey;
import '../widgets/logout_action.dart';
import '../widgets/ui_kit.dart';
import 'app_layout.dart';
import 'desktop_nav.dart';

/// Boshqaruvchining desktopdagi doimiy yon paneli.
///
/// Telefondagi pastki menyu va "Boshqaruv" sahifasining o'rnini bosadi:
/// ish bo'limlari va boshqaruvning barcha bo'limlari bir joyda, har biri
/// bitta bosishda ochiladi.
///
/// Navigator'dan tashqarida turgani uchun sahifalarni [appNavigatorKey]
/// orqali ochadi. Shu sababdan bu yerda `Tooltip` ishlatilmaydi (unga
/// Navigator'ning Overlay'i kerak).
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key});

  NavigatorState? get _navigator => appNavigatorKey.currentState;

  /// Ish bo'limini ko'rsatadi - ustida ochiq sahifalar bo'lsa yopiladi.
  void _openTab(int index) {
    _navigator?.popUntil((route) => route.isFirst);
    DesktopNav.instance.selectTab(index);
  }

  void _openPage(AdminDestination destination) {
    final user = DesktopNav.instance.user;
    if (user == null) return;
    _navigator?.pushAndRemoveUntil(
      destination.route(user),
      (route) => route.isFirst,
    );
  }

  Future<void> _newOrder() async {
    final user = DesktopNav.instance.user;
    final navigator = _navigator;
    if (user == null || navigator == null) return;
    final orderId = await navigator.pushAndRemoveUntil<int>(
      MaterialPageRoute(
        builder: (_) => NewOrderScreen(
          currentUserId: user.id,
          currentUserName: user.name,
          access: const StaffAccess.admin(),
        ),
      ),
      (route) => route.isFirst,
    );
    if (orderId == null) return;
    appMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text('Buyurtma #$orderId yaratildi')),
    );
  }

  void _logout() {
    // Dialog Navigator ichida ochilishi kerak - yon panelning o'zida
    // Navigator yo'q.
    final context = _navigator?.overlay?.context;
    if (context != null) LogoutAction.confirmAndLogout(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nav = DesktopNav.instance;
    final activePage = nav.activePageId;
    final tabs = nav.tabs;

    return SizedBox(
      width: Breakpoints.sidebarWidth,
      child: Material(
        color: context.colorSurface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: context.colorBorder)),
          ),
          // Dialog ochiq paytda panel bosilmaydi: aks holda to'ldirilayotgan
          // forma ogohlantirishsiz yopilib ketardi.
          child: IgnorePointer(
            ignoring: nav.modalOpen,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: nav.modalOpen ? 0.5 : 1,
              child: SafeArea(
                right: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 14, 14),
                      child: Row(
                        children: [
                          const AppMark(size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  appName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  nav.branchName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: FilledButton.icon(
                        onPressed: _newOrder,
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: const OneLineLabel('Yangi buyurtma'),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                        children: [
                          const _GroupLabel('Ish jarayoni'),
                          for (var i = 0; i < tabs.length; i++)
                            _SidebarItem(
                              icon: tabs[i].icon,
                              color: AppColors.primary,
                              label: tabs[i].label,
                              badge: tabs[i].badge,
                              selected: activePage == null && nav.tabIndex == i,
                              onTap: () => _openTab(i),
                            ),
                          _pageItem(nazoratDestination, activePage),
                          for (final group in adminGroups) ...[
                            _GroupLabel(group.title),
                            for (final item in group.items)
                              _pageItem(item, activePage),
                          ],
                        ],
                      ),
                    ),
                    Divider(height: 1, color: context.colorBorder),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                      child: Row(
                        children: [
                          InitialsAvatar(name: nav.user?.name ?? '', size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nav.user?.name ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                                Text('Boshqaruvchi',
                                    style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: _logout,
                            icon: const Icon(Icons.logout_rounded, size: 20),
                            color: AppColors.danger,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageItem(AdminDestination item, String? activePage) => _SidebarItem(
        icon: item.icon,
        color: item.color,
        label: item.title,
        badge: DesktopNav.instance.badgeOf(item.id),
        selected: activePage == item.id,
        onTap: () => _openPage(item),
      );
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: context.colorTextSecondary,
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Material(
        color: selected
            ? AppColors.primary
                .withValues(alpha: context.isDarkMode ? 0.26 : 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
            child: Row(
              children: [
                IconBubble(icon: icon, color: color, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? primary : null,
                    ),
                  ),
                ),
                if (badge > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
