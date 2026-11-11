import 'package:flutter/material.dart';

import '../models/staff_access.dart';
import '../screens/settings/settings_screen.dart';
import '../services/workspace.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';

/// Bo'lim sarlavhasi: bo'lim ikonkasi, nomi va tagida kim kirgani va
/// qaysi filial. Ustiga bosilsa ilova sozlamalari ochiladi.
class EmployeeAppBarTitle extends StatelessWidget {
  const EmployeeAppBarTitle({
    super.key,
    required this.title,
    required this.employeeName,
    required this.access,
    this.icon,
    this.color = AppColors.primary,
  });

  final String title;
  final String employeeName;
  final StaffAccess access;

  /// Bo'lim ikonkasi - berilsa sarlavha chap tomonida chiqadi.
  final IconData? icon;
  final Color color;

  /// "Ali Valiyev · Markaziy" - kim kirgani va qaysi filial.
  String get _subtitle {
    final who = access.isAdmin ? 'Boshqaruvchi' : employeeName;
    final branch = Workspace.instance.branchName;
    return branch.isEmpty ? who : '$who · $branch';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              SettingsScreen(employeeName: employeeName, access: access),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              IconBubble(icon: icon!, color: color, size: 38),
              const SizedBox(width: 11),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                  Text(
                    _subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
