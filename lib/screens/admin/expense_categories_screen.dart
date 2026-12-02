import 'package:flutter/material.dart';

import '../../models/expense.dart';
import '../../services/expense_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/expense_category_widgets.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';

/// Tez qo'shish uchun tayyor nomlar.
const _suggestions = [
  'Kimyo vositalari',
  'Yoqilg\'i',
  'Ijara',
  'Kommunal',
  'Ta\'mirlash',
  'Oziq-ovqat',
  'Qadoqlash',
  'Reklama',
];

/// Chiqim kategoriyalarini boshqarish (faqat boshqaruvchi): qo'shish,
/// nomini/rangini o'zgartirish, tartiblash va o'chirish.
class ExpenseCategoriesScreen extends StatefulWidget {
  const ExpenseCategoriesScreen({super.key});

  @override
  State<ExpenseCategoriesScreen> createState() =>
      _ExpenseCategoriesScreenState();
}

class _ExpenseCategoriesScreenState extends State<ExpenseCategoriesScreen> {
  final _service = ExpenseService();
  late Stream<List<ExpenseCategory>> _stream = _service.streamCategories();

  /// Sudrab tartiblangan, lekin hali serverdan qaytmagan ro'yxat -
  /// elementlar orqaga "sakramasligi" uchun.
  List<ExpenseCategory>? _optimistic;

  Future<void> _edit(List<ExpenseCategory> all,
      {ExpenseCategory? category}) async {
    final result = await showDialog<_CategoryDraft>(
      context: context,
      builder: (_) => _CategoryDialog(
        category: category,
        takenNames: {
          for (final c in all)
            if (c.id != category?.id) c.name.toLowerCase(),
          ExpenseCategory.other.name.toLowerCase(),
        },
        initialColor: category?.color ?? _nextColor(all),
      ),
    );
    if (result == null) return;
    if (category == null) {
      await _service.addCategory(
        result.name,
        order: all.length,
        color: result.color,
      );
    } else {
      await _service.updateCategory(
        category,
        name: result.name,
        color: result.color,
      );
    }
  }

  Future<void> _quickAdd(List<ExpenseCategory> all, String name) =>
      _service.addCategory(name, order: all.length, color: _nextColor(all));

  /// Hali ishlatilmagan birinchi rang.
  int _nextColor(List<ExpenseCategory> all) {
    final used = {
      for (final c in all) c.color % expenseCategoryPalette.length,
    };
    for (var i = 0; i < expenseCategoryPalette.length; i++) {
      if (!used.contains(i)) return i;
    }
    return all.length % expenseCategoryPalette.length;
  }

  Future<void> _delete(ExpenseCategory category) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kategoriyani o\'chirish'),
        content: Text(
          '"${category.name}" o\'chiriladi. Unga tegishli chiqimlar '
          'o\'chmaydi - ular "Boshqa" kategoriyasiga tushadi va keyin '
          'istalgan kategoriyaga o\'tkazish mumkin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('O\'chirish'),
          ),
        ],
      ),
    );
    if (ok == true) await _service.deleteCategory(category);
  }

  Future<void> _reorder(
      List<ExpenseCategory> list, int oldIndex, int newIndex) async {
    final next = [...list];
    if (newIndex > oldIndex) newIndex -= 1;
    next.insert(newIndex, next.removeAt(oldIndex));
    setState(() => _optimistic = next);
    try {
      await _service.reorderCategories(next);
    } finally {
      if (mounted) setState(() => _optimistic = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<List<ExpenseCategory>>(
      stream: _stream,
      builder: (context, snapshot) {
        final all = snapshot.data;
        return Scaffold(
          appBar: AppBar(title: const Text('Chiqim kategoriyalari')),
          floatingActionButton: all == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _edit(all),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Kategoriya'),
                ),
          body: Builder(builder: (context) {
            if (snapshot.hasError) {
              return StreamErrorView(
                error: snapshot.error!,
                onRetry: () =>
                    setState(() => _stream = _service.streamCategories()),
              );
            }
            if (all == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final list = _optimistic ?? all;
            final unused = _suggestions
                .where((s) =>
                    !all.any((c) => c.name.toLowerCase() == s.toLowerCase()))
                .toList();
            final bottom = MediaQuery.of(context).padding.bottom;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: AppCard(
                          color: AppColors.primary.withValues(alpha: 0.05),
                          borderColor:
                              AppColors.primary.withValues(alpha: 0.25),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const IconBubble(
                                icon: Icons.info_outline_rounded,
                                color: AppColors.primary,
                                size: 34,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Xodimlar chiqim yozganda shu ro\'yxatdan '
                                  'tanlaydi. Tartibni o\'zgartirish uchun '
                                  'qatorni bosib turib suring.',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (unused.isNotEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Tez qo\'shish',
                                  style: theme.textTheme.titleSmall),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final name in unused)
                                    ActionChip(
                                      avatar: const Icon(Icons.add_rounded,
                                          size: 18),
                                      label: Text(name),
                                      onPressed: () => _quickAdd(all, name),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(20, 22, 16, 8),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          'Kategoriyalar',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                      ),
                    ),
                    if (list.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverToBoxAdapter(
                          child: AppCard(
                            child: Text(
                              'Hali kategoriya yo\'q. Yuqoridagi tayyor '
                              'nomlardan yoki "Kategoriya" tugmasidan qo\'shing.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverReorderableList(
                          itemCount: list.length,
                          onReorder: (a, b) => _reorder(list, a, b),
                          proxyDecorator: (child, _, __) => Material(
                            color: Colors.transparent,
                            elevation: 6,
                            borderRadius: BorderRadius.circular(16),
                            child: child,
                          ),
                          itemBuilder: (context, i) {
                            final c = list[i];
                            return Padding(
                              key: ValueKey(c.id),
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _CategoryTile(
                                category: c,
                                index: i,
                                onEdit: () => _edit(all, category: c),
                                onDelete: () => _delete(c),
                              ),
                            );
                          },
                        ),
                      ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 96 + bottom),
                      sliver: SliverToBoxAdapter(
                        child: AppCard(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          child: Row(
                            children: [
                              const CategoryDot(
                                  category: ExpenseCategory.other, size: 38),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Boshqa',
                                        style: theme.textTheme.titleSmall),
                                    Text(
                                      'Doimiy. Kategoriyasiz va eski chiqimlar '
                                      'shu yerda.',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.lock_outline_rounded,
                                  size: 18, color: context.colorTextSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.index,
    required this.onEdit,
    required this.onDelete,
  });

  final ExpenseCategory category;
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onEdit,
      radius: 16,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Icon(Icons.drag_indicator_rounded,
                  color: context.colorTextSecondary),
            ),
          ),
          CategoryDot(category: category, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          IconButton(
            tooltip: 'Tahrirlash',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'O\'chirish',
            onPressed: onDelete,
            color: AppColors.danger,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _CategoryDraft {
  const _CategoryDraft(this.name, this.color);
  final String name;
  final int color;
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({
    required this.category,
    required this.takenNames,
    required this.initialColor,
  });

  final ExpenseCategory? category;
  final Set<String> takenNames;
  final int initialColor;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _nameCtrl = TextEditingController(text: widget.category?.name);
  late int _color = widget.initialColor % expenseCategoryPalette.length;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _error = 'Nomini kiriting');
      return;
    }
    if (name.length > 40) {
      setState(() => _error = 'Nomi juda uzun (40 belgigacha)');
      return;
    }
    if (widget.takenNames.contains(name.toLowerCase())) {
      setState(() => _error = 'Bunday kategoriya bor');
      return;
    }
    Navigator.of(context).pop(_CategoryDraft(name, _color));
  }

  @override
  Widget build(BuildContext context) {
    final preview = ExpenseCategory(
      id: 'preview',
      name: _nameCtrl.text.trim().isEmpty ? 'K' : _nameCtrl.text.trim(),
      color: _color,
    );
    return AlertDialog(
      title: Text(widget.category == null
          ? 'Yangi kategoriya'
          : 'Kategoriyani tahrirlash'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryDot(category: preview, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    autofocus: true,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Nomi',
                      hintText: 'masalan: Kimyo vositalari',
                      errorText: _error,
                      counterText: '',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text('Rangi', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < expenseCategoryPalette.length; i++)
                  Semantics(
                    button: true,
                    selected: _color == i,
                    label: 'Rang ${i + 1}',
                    child: InkWell(
                      onTap: () => setState(() => _color = i),
                      customBorder: const CircleBorder(),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: expenseCategoryPalette[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == i
                                ? context.colorTextPrimary
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: _color == i
                            ? const Icon(Icons.check_rounded,
                                color: Colors.white, size: 18)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Bekor qilish'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.category == null ? 'Qo\'shish' : 'Saqlash'),
        ),
      ],
    );
  }
}
