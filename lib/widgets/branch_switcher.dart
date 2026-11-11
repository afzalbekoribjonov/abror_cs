import 'package:flutter/material.dart';

import '../models/branch.dart';
import '../screens/admin/branch_form_screen.dart';
import '../screens/admin/branches_screen.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';

/// Bosh sahifaning chap yuqorisidagi filial nomi.
///
/// Bosilganda filiallar ro'yxati ochiladi - boshqasini tanlash bilan
/// butun ilova (bo'limlar, statistika, kassa) o'sha filialga o'tadi.
class BranchSwitcher extends StatelessWidget {
  const BranchSwitcher({
    super.key,
    required this.branch,
    required this.branches,
    required this.onSelect,
    this.onDark = false,
  });

  final Branch branch;
  final List<Branch> branches;
  final ValueChanged<Branch>? onSelect;

  /// Rangli (gradient) fon ustida - oq yozuv.
  final bool onDark;

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<Branch>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _BranchSheet(current: branch, branches: branches),
    );
    if (picked != null && picked.id != branch.id) onSelect?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final interactive = onSelect != null;
    final fg = onDark ? Colors.white : context.colorTextPrimary;
    final sub = onDark ? Colors.white70 : context.colorTextSecondary;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: interactive ? () => _open(context) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: onDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: onDark
                    ? Border.all(color: Colors.white.withValues(alpha: 0.22))
                    : null,
              ),
              child: Icon(Icons.storefront_rounded,
                  size: 20, color: onDark ? Colors.white : AppColors.primary),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          branch.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                      if (interactive)
                        Icon(Icons.keyboard_arrow_down_rounded,
                            size: 22, color: fg),
                    ],
                  ),
                  Text(
                    branch.paused
                        ? 'Faoliyati to\'xtatilgan'
                        : branches.length > 1
                            ? 'Filial · ${branches.length} ta'
                            : 'Filial',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: branch.paused && !onDark ? AppColors.warning : sub,
                      fontWeight: branch.paused ? FontWeight.w700 : null,
                    ),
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

class _BranchSheet extends StatelessWidget {
  const _BranchSheet({required this.current, required this.branches});

  final Branch current;
  final List<Branch> branches;

  Future<void> _create(BuildContext context) async {
    final navigator = Navigator.of(context);
    final created = await navigator.push<Branch>(
      MaterialPageRoute(
        builder: (_) => BranchFormScreen(existing: branches),
      ),
    );
    if (created != null) navigator.pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canAdd = branches.length < Branch.limit;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Filiallar', style: theme.textTheme.titleLarge),
                ),
                TextButton.icon(
                  onPressed: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(MaterialPageRoute(
                      builder: (_) => const BranchesScreen(),
                    ));
                  },
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Boshqarish'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final branch in branches)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _BranchTile(
                  branch: branch,
                  selected: branch.id == current.id,
                  onTap: () => Navigator.of(context).pop(branch),
                ),
              ),
            if (canAdd)
              OutlinedButton.icon(
                onPressed: () => _create(context),
                icon: const Icon(Icons.add_business_rounded, size: 19),
                label:
                    Text('Yangi filial (${branches.length}/${Branch.limit})'),
              ),
          ],
        ),
      ),
    );
  }
}

class _BranchTile extends StatelessWidget {
  const _BranchTile({
    required this.branch,
    required this.selected,
    required this.onTap,
  });

  final Branch branch;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.10)
          : context.colorSurfaceMuted,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.6)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              IconBubble(
                icon: Icons.storefront_rounded,
                color: selected ? AppColors.primary : AppColors.statusWarehouse,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  branch.displayName,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (branch.paused) ...[
                const Pill(label: 'To\'xtatilgan', color: AppColors.warning),
                const SizedBox(width: 8),
              ],
              if (selected)
                const Icon(Icons.check_circle_rounded,
                    size: 22, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}
