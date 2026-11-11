import 'package:flutter/material.dart';

import '../../models/branch.dart';
import '../../services/branch_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';
import 'branch_form_screen.dart';

/// Filiallar: nomini o'zgartirish, faoliyatini to'xtatish/tiklash,
/// o'chirish va yangi filial ochish (jami [Branch.limit] tagacha).
class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

enum _BranchAction { rename, pause, resume, delete }

class _BranchesScreenState extends State<BranchesScreen> {
  late Stream<List<Branch>> _stream = BranchService().streamBranches();
  final _service = BranchService();

  void _openForm(List<Branch> branches, {Branch? branch}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BranchFormScreen(existing: branches, branch: branch),
      ),
    );
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.danger : null,
      ),
    );
  }

  Future<void> _onAction(
      _BranchAction action, Branch branch, List<Branch> branches) async {
    switch (action) {
      case _BranchAction.rename:
        _openForm(branches, branch: branch);
      case _BranchAction.pause:
        await _pause(branch);
      case _BranchAction.resume:
        await _setPaused(branch, false);
      case _BranchAction.delete:
        await _delete(branch, branches);
    }
  }

  Future<void> _setPaused(Branch branch, bool paused) async {
    try {
      await _service.setPaused(branch.id, paused);
      _snack(paused
          ? '${branch.displayName} faoliyati to\'xtatildi'
          : '${branch.displayName} faoliyati tiklandi');
    } on BranchServiceException catch (e) {
      _snack(e.message, error: true);
    }
  }

  Future<void> _pause(Branch branch) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.pause_circle_rounded,
            color: AppColors.warning, size: 36),
        title: Text('${branch.displayName} to\'xtatilsinmi?'),
        content: const Text(
          'Filial xodimlari tizimdan chiqariladi va kira olmaydi. '
          'Ma\'lumotlar saqlanib qoladi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('To\'xtatish'),
          ),
        ],
      ),
    );
    if (ok == true) await _setPaused(branch, true);
  }

  Future<void> _delete(Branch branch, List<Branch> branches) async {
    if (branches.length <= 1) {
      _snack('Yagona filialni o\'chirib bo\'lmaydi', error: true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteDialog(branch: branch),
    );
    if (confirmed != true || !mounted) return;

    final progress = ValueNotifier<String>('Tayyorlanmoqda');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<String>(
            valueListenable: progress,
            builder: (_, step, __) => Row(
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(step)),
              ],
            ),
          ),
        ),
      ),
    );

    String? error;
    try {
      await _service.deleteBranch(
        branch.id,
        onProgress: (step) => progress.value = step,
      );
    } on BranchServiceException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Kutilmagan xatolik. Qayta urining.';
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    progress.dispose();
    if (error != null) {
      _snack(error, error: true);
    } else {
      _snack('${branch.displayName} o\'chirildi');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Filiallar')),
      body: StreamBuilder<List<Branch>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StreamErrorView(
              error: snapshot.error!,
              onRetry: () =>
                  setState(() => _stream = BranchService().streamBranches()),
            );
          }
          final branches = snapshot.data;
          if (branches == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final currentId = Workspace.instance.branch?.id;
          final canAdd = branches.length < Branch.limit;

          return ListView(
            padding: EdgeInsets.fromLTRB(
                16, 8, 16, 28 + MediaQuery.of(context).padding.bottom),
            children: [
              for (final branch in branches) ...[
                AppCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                  child: Row(
                    children: [
                      IconBubble(
                        icon: Icons.storefront_rounded,
                        color: branch.paused
                            ? AppColors.warning
                            : AppColors.primary,
                        size: 44,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(branch.displayName,
                                style: theme.textTheme.titleMedium),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (branch.paused)
                                  const Pill(
                                    label: 'To\'xtatilgan',
                                    color: AppColors.warning,
                                    icon: Icons.pause_rounded,
                                  )
                                else
                                  const Pill(
                                    label: 'Faol',
                                    color: AppColors.success,
                                  ),
                                if (branch.id == currentId)
                                  const Pill(
                                    label: 'Hozir ochiq',
                                    color: AppColors.primary,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<_BranchAction>(
                        tooltip: 'Amallar',
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (a) => _onAction(a, branch, branches),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: _BranchAction.rename,
                            child: _MenuRow(
                              icon: Icons.edit_outlined,
                              label: 'Nomini o\'zgartirish',
                            ),
                          ),
                          if (branch.paused)
                            const PopupMenuItem(
                              value: _BranchAction.resume,
                              child: _MenuRow(
                                icon: Icons.play_circle_outline_rounded,
                                label: 'Faoliyatini tiklash',
                                color: AppColors.success,
                              ),
                            )
                          else
                            const PopupMenuItem(
                              value: _BranchAction.pause,
                              child: _MenuRow(
                                icon: Icons.pause_circle_outline_rounded,
                                label: 'Faoliyatini to\'xtatish',
                                color: AppColors.warning,
                              ),
                            ),
                          if (branches.length > 1)
                            const PopupMenuItem(
                              value: _BranchAction.delete,
                              child: _MenuRow(
                                icon: Icons.delete_outline_rounded,
                                label: 'O\'chirish',
                                color: AppColors.danger,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 4),
              if (canAdd)
                FilledButton.icon(
                  onPressed: () => _openForm(branches),
                  icon: const Icon(Icons.add_business_rounded),
                  label:
                      Text('Yangi filial (${branches.length}/${Branch.limit})'),
                )
              else
                Text(
                  'Filiallar limiti: ${Branch.limit} ta',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color ?? context.colorTextSecondary),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    );
  }
}

/// O'chirishni tasdiqlash - tasodifan o'chib ketmasligi uchun filial nomi
/// qo'lda yoziladi.
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.branch});

  final Branch branch;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _ctrl = TextEditingController();

  bool get _matches =>
      _ctrl.text.trim().toLowerCase() ==
      widget.branch.displayName.trim().toLowerCase();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: const Icon(Icons.delete_forever_rounded,
          color: AppColors.danger, size: 36),
      title: Text('${widget.branch.displayName} o\'chirilsinmi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Filialning barcha buyurtmalari, xodimlari, narxlari, chiqimlari '
            'va kassa tarixi butunlay o\'chadi. Buni qaytarib bo\'lmaydi.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Tasdiqlash uchun filial nomini yozing',
              hintText: widget.branch.displayName,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Bekor qilish'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: _matches ? () => Navigator.of(context).pop(true) : null,
          child: const Text('O\'chirish'),
        ),
      ],
    );
  }
}
