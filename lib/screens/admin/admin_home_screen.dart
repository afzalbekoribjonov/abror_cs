import 'package:flutter/material.dart';

import '../../branding/logo.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../widgets/logout_action.dart';
import '../../widgets/ui_kit.dart';
import 'admin_destinations.dart';

/// Boshqaruv paneli - moliya, buyurtmalar va sozlamalar guruhlab
/// joylashtirilgan. Kundalik holat bosh sahifada.
///
/// Bo'limlar ro'yxati [adminGroups] dan olinadi - desktopdagi yon panel
/// ham aynan shu ro'yxatni ishlatadi.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
  });

  final String currentUserId;
  final String currentUserName;

  @override
  Widget build(BuildContext context) {
    final AdminUser user = (id: currentUserId, name: currentUserName);
    return Scaffold(
      appBar: AppBar(title: const Text('Boshqaruv')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 4, 16, 28 + MediaQuery.of(context).padding.bottom),
        children: [
          _ProfileCard(login: currentUserName),
          for (final group in adminGroups) ...[
            const SizedBox(height: 24),
            SectionTitle(title: group.title),
            NavGroup(children: [
              for (final item in group.items)
                NavRow(
                  icon: item.icon,
                  color: item.color,
                  title: item.title,
                  subtitle: item.subtitle,
                  onTap: () => Navigator.of(context).push(item.route(user)),
                ),
            ]),
          ],
          const SizedBox(height: 24),
          NavGroup(children: [
            NavRow(
              icon: Icons.logout_rounded,
              color: AppColors.danger,
              title: 'Tizimdan chiqish',
              onTap: () => LogoutAction.confirmAndLogout(context),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Panel tepasidagi kartochka: ilova, boshqaruvchi va joriy filial.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.login});

  final String login;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const AppMark(size: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  login,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 2),
                Text(
                  'Boshqaruvchi · ${Workspace.instance.branchName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
          Text(
            appName,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
