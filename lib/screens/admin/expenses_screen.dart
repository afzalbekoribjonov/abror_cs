import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/expense.dart';
import '../../models/finance.dart';
import '../../services/expense_service.dart';
import '../../services/workspace.dart';
import '../../theme/app_colors.dart';
import '../../utils/dashboard_stats.dart' show compactSom;
import '../../utils/date_utils.dart';
import '../../utils/money.dart';
import '../../utils/number_format.dart';
import '../../widgets/money_form_sheet.dart' show showConfirmWithNote;
import '../../widgets/expense_category_widgets.dart';
import '../../widgets/period_picker.dart';
import '../../widgets/report_hero.dart';
import '../../widgets/stream_error_view.dart';
import '../../widgets/ui_kit.dart';
import 'expense_categories_screen.dart';

final _dateFormat = DateFormat('dd.MM.yyyy');

/// Sex chiqimlari.
///
/// Boshqaruvchi: davr bo'yicha jami, kategoriyalar ulushi, tasdiq
/// kutayotgan xodim chiqimlari, har bir chiqimni tahrirlash, boshqa
/// kategoriyaga o'tkazish va o'chirish. Xodim (Chiqimlar vakolati bilan):
/// ro'yxatni ko'radi, kategoriyani tanlab chiqim qo'shadi - u boshqaruvchi
/// tasdiqlagach hisobga (va kassaga) tushadi.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
  });

  final String currentUserId;
  final String currentUserName;

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final _service = ExpenseService();
  final bool _isAdmin = Workspace.instance.isAdmin;

  PeriodSelection _selection = PeriodSelection.currentMonth();

  /// null - hammasi; aks holda shu kategoriya (bo'sh id - "Boshqa").
  String? _categoryFilter;

  late Stream<List<Expense>> _expensesStream = _buildStream();
  late final Stream<List<ExpenseCategory>> _categoriesStream =
      _service.streamCategories();
  late final Stream<List<Expense>> _pendingStream = _service.streamPending();

  Stream<List<Expense>> _buildStream() =>
      _service.streamExpensesBetween(_selection.start, _selection.end);

  void _onPeriodChanged(PeriodSelection selection) {
    setState(() {
      _selection = selection;
      _expensesStream = _buildStream();
    });
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _openForm(List<ExpenseCategory> categories,
      {Expense? expense}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => ExpenseFormSheet(
        expense: expense,
        service: _service,
        categories: categories,
        isAdmin: _isAdmin,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
      ),
    );
    if (saved == true && mounted && expense == null && !_isAdmin) {
      _toast('Chiqim yuborildi. Boshqaruvchi tasdiqlagach hisobga tushadi.');
    }
  }

  bool _canEdit(Expense e) =>
      _isAdmin || (e.isPending && e.createdBy == widget.currentUserId);

  Future<void> _confirmDelete(Expense expense) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chiqimni o\'chirish'),
        content: Text(
          '"${expense.title}" (${fmtSom(expense.amount)}) o\'chiriladi.'
          '${expense.applied ? ' Ayirilgan pul ${expense.source == ExpenseSource.hand ? 'xodim hisobiga' : 'kassaga'} qaytariladi.' : ''}',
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
    if (ok != true) return;
    await _service.deleteExpense(
      expense,
      byId: widget.currentUserId,
      byName: widget.currentUserName,
    );
  }

  Future<void> _approve(Expense e) async {
    await _service.approve(
      e,
      byId: widget.currentUserId,
      byName: widget.currentUserName,
    );
    if (mounted) _toast('Tasdiqlandi · ${fmtSom(e.amount)}');
  }

  Future<void> _reject(Expense e) async {
    final reason = await showConfirmWithNote(
      context,
      title: 'Chiqimni rad etish',
      message: '${e.createdByName} yozgan "${e.title}" '
          '(${fmtSom(e.amount)}) rad etiladi va hisobga tushmaydi.',
      confirmLabel: 'Rad etish',
    );
    if (reason == null) return;
    await _service.reject(
      e,
      byId: widget.currentUserId,
      byName: widget.currentUserName,
      reason: reason,
    );
  }

  /// Bir yoki bir nechta chiqimni boshqa kategoriyaga o'tkazish.
  Future<void> _moveCategory(
      List<Expense> list, List<ExpenseCategory> categories) async {
    if (list.isEmpty) return;
    final ids = {for (final e in list) categoryOf(e, categories).id};
    final current = ids.length == 1 ? ids.first : null;
    final picked = await showModalBottomSheet<ExpenseCategory>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Qaysi kategoriyaga o\'tkazilsin?',
                      style: Theme.of(ctx).textTheme.titleMedium),
                  if (list.length > 1)
                    Text(
                      '${list.length} ta chiqim · ${fmtSom(_sumOf(list))}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            for (final c in [...categories, ExpenseCategory.other])
              ListTile(
                leading: CategoryDot(category: c, size: 30),
                title: Text(c.name),
                trailing: c.id == current
                    ? const Icon(Icons.check_rounded, color: AppColors.success)
                    : null,
                onTap: () => Navigator.of(ctx).pop(c),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked.id == current) return;
    await _service.moveToCategory(list, picked.id);
    if (mounted) {
      _toast(list.length == 1
          ? '"${picked.name}" kategoriyasiga o\'tkazildi'
          : '${list.length} ta chiqim "${picked.name}" kategoriyasiga '
              'o\'tkazildi');
    }
  }

  void _openDetails(Expense e, List<ExpenseCategory> categories) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (ctx) => _ExpenseDetails(
        expense: e,
        category: categoryOf(e, categories),
        canEdit: _canEdit(e),
        isAdmin: _isAdmin,
        onEdit: () {
          Navigator.of(ctx).pop();
          _openForm(categories, expense: e);
        },
        onMove: () {
          Navigator.of(ctx).pop();
          _moveCategory([e], categories);
        },
        onDelete: () {
          Navigator.of(ctx).pop();
          _confirmDelete(e);
        },
        onApprove: () {
          Navigator.of(ctx).pop();
          _approve(e);
        },
        onReject: () {
          Navigator.of(ctx).pop();
          _reject(e);
        },
      ),
    );
  }

  void _openCategories() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const ExpenseCategoriesScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ExpenseCategory>>(
      stream: _categoriesStream,
      builder: (context, catSnap) {
        final categories = catSnap.data ?? const <ExpenseCategory>[];
        return Scaffold(
          appBar: AppBar(
            title: const Text('Chiqimlar'),
            actions: [
              if (_isAdmin)
                IconButton(
                  tooltip: 'Kategoriyalar',
                  icon: const Icon(Icons.category_rounded),
                  onPressed: () => _openCategories(),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(categories),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Chiqim qo\'shish'),
          ),
          body: StreamBuilder<List<Expense>>(
            stream: _expensesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return StreamErrorView(
                  error: snapshot.error!,
                  onRetry: () =>
                      setState(() => _expensesStream = _buildStream()),
                );
              }
              final expenses = snapshot.data;
              return StreamBuilder<List<Expense>>(
                stream: _pendingStream,
                builder: (context, pendingSnap) {
                  return _body(
                    expenses,
                    pendingSnap.data ?? const [],
                    categories,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _body(
    List<Expense>? expenses,
    List<Expense> pending,
    List<ExpenseCategory> categories,
  ) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).padding.bottom;
    if (expenses == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PeriodPickerBar(selection: _selection, onChanged: _onPeriodChanged),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 60),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    final approved = expenses.where((e) => e.isApproved).toList();
    final total = approvedExpenseTotal(approved);
    final fromKassa = approvedExpenseTotal(
        approved.where((e) => e.source == ExpenseSource.kassa));

    // Kategoriyalar bo'yicha (faqat tasdiqlanganlar).
    final byCategory = <String, double>{};
    final counts = <String, int>{};
    for (final e in approved) {
      final c = categoryOf(e, categories);
      byCategory[c.id] = (byCategory[c.id] ?? 0) + e.amount;
      counts[c.id] = (counts[c.id] ?? 0) + 1;
    }
    final shares = [
      for (final c in [...categories, ExpenseCategory.other])
        if ((byCategory[c.id] ?? 0) > 0)
          (category: c, amount: byCategory[c.id]!, count: counts[c.id]!),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final mine = _isAdmin
        ? pending
        : pending.where((e) => e.createdBy == widget.currentUserId).toList();

    final filtered = _categoryFilter == null
        ? expenses
        : expenses
            .where((e) => categoryOf(e, categories).id == _categoryFilter)
            .toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 96 + bottom),
      children: [
        PeriodPickerBar(selection: _selection, onChanged: _onPeriodChanged),
        const SizedBox(height: 14),
        ReportHero(
          icon: Icons.receipt_long_rounded,
          caption: 'Chiqimlar · ${_selection.fullLabel}',
          value: fmtSom(total),
          chips: [
            HeroChip(
              icon: Icons.account_balance_rounded,
              label: 'Kassadan ${formatAmount(fromKassa)}',
            ),
            if (pending.isNotEmpty)
              HeroChip(
                icon: Icons.hourglass_top_rounded,
                label: 'Tasdiq kutmoqda ${pending.length} ta',
              ),
          ],
          stats: [
            HeroStat(value: '${approved.length}', label: 'Chiqim'),
            HeroStat(value: '${shares.length}', label: 'Kategoriya'),
            HeroStat(
              value:
                  approved.isEmpty ? '0' : compactSom(total / approved.length),
              label: 'O\'rtacha',
            ),
          ],
        ),
        if (mine.isNotEmpty) ...[
          const SizedBox(height: 22),
          SectionTitle(
            title: _isAdmin ? 'Tasdiq kutmoqda' : 'Yuborilgan chiqimlarim',
            subtitle: '${mine.length} ta · ${fmtSom(_sumOf(mine))}',
          ),
          for (final e in mine) ...[
            _PendingCard(
              expense: e,
              category: categoryOf(e, categories),
              isAdmin: _isAdmin,
              onApprove: () => _approve(e),
              onReject: () => _reject(e),
              onTap: () => _openDetails(e, categories),
            ),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 22),
        SectionTitle(
          title: 'Kategoriyalar bo\'yicha',
          actionLabel: _isAdmin ? 'Boshqarish' : null,
          onAction: _isAdmin ? () => _openCategories() : null,
        ),
        if (shares.isEmpty)
          AppCard(
            child: Text(
              categories.isEmpty && _isAdmin
                  ? 'Hali kategoriya yaratilmagan. "Boshqarish" orqali '
                      'kategoriyalarni (Kimyo, Yoqilg\'i, Ijara...) qo\'shing - '
                      'xodimlar chiqim yozganda shulardan tanlaydi.'
                  : 'Bu davrda tasdiqlangan chiqim yo\'q.',
              style: theme.textTheme.bodySmall,
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final s in shares)
                  _ShareRow(
                    category: s.category,
                    amount: s.amount,
                    count: s.count,
                    share: total <= 0 ? 0 : s.amount / total,
                    selected: _categoryFilter == s.category.id,
                    onTap: () => setState(() => _categoryFilter =
                        _categoryFilter == s.category.id
                            ? null
                            : s.category.id),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        SectionTitle(
          title: _categoryFilter == null
              ? 'Barcha chiqimlar'
              : _categoryById(_categoryFilter!, categories).name,
          subtitle: '${filtered.length} ta',
          trailing: _isAdmin && _categoryFilter != null && filtered.isNotEmpty
              ? IconButton(
                  tooltip: 'Hammasini boshqa kategoriyaga o\'tkazish',
                  icon: const Icon(Icons.drive_file_move_outline),
                  onPressed: () => _moveCategory(filtered, categories),
                )
              : null,
          actionLabel: _categoryFilter == null ? null : 'Hammasi',
          onAction: _categoryFilter == null
              ? null
              : () => setState(() => _categoryFilter = null),
        ),
        if (filtered.isEmpty)
          AppCard(
            child: Text('Bu davrda chiqim yozilmagan',
                style: theme.textTheme.bodySmall),
          )
        else
          ..._grouped(filtered, categories),
      ],
    );
  }

  /// Kunlar bo'yicha guruhlangan ro'yxat.
  List<Widget> _grouped(
      List<Expense> expenses, List<ExpenseCategory> categories) {
    final theme = Theme.of(context);
    final byDay = <DateTime, List<Expense>>{};
    for (final e in expenses) {
      final d = startOfDay(DateTime.fromMillisecondsSinceEpoch(e.spentAt));
      (byDay[d] ??= []).add(e);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in days) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  dayWithWeekdayLabel(d),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text(
                fmtSom(approvedExpenseTotal(byDay[d]!)),
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < byDay[d]!.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 64, color: context.colorBorder),
                _ExpenseTile(
                  expense: byDay[d]![i],
                  category: categoryOf(byDay[d]![i], categories),
                  onTap: () => _openDetails(byDay[d]![i], categories),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
    ];
  }
}

/// Ro'yxatdagi summa (holatidan qat'i nazar) - kutayotganlar sarlavhasi.
double _sumOf(Iterable<Expense> list) =>
    som(list.fold<double>(0, (s, e) => s + e.amount));

/// Id bo'yicha kategoriya; topilmasa - "Boshqa".
ExpenseCategory _categoryById(String id, List<ExpenseCategory> categories) {
  for (final c in categories) {
    if (c.id == id) return c;
  }
  return ExpenseCategory.other;
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.category,
    required this.amount,
    required this.count,
    required this.share,
    required this.selected,
    required this.onTap,
  });

  final ExpenseCategory category;
  final double amount;
  final int count;
  final double share;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorOfCategory(category);
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected ? color.withValues(alpha: 0.07) : null,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            CategoryDot(category: category, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        fmtSom(amount),
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: share.clamp(0.0, 1.0),
                            minHeight: 6,
                            color: color,
                            backgroundColor: context.colorSurfaceMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 76,
                        child: Text(
                          '${(share * 100).toStringAsFixed(share < 0.1 ? 1 : 0)}% · $count ta',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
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

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.category,
    required this.onTap,
  });

  final Expense expense;
  final ExpenseCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = expense;
    final statusColor = e.isPending
        ? AppColors.warning
        : e.isRejected
            ? AppColors.danger
            : null;
    final sub = [
      category.name,
      if (e.createdByName.isNotEmpty) e.createdByName,
      if (e.isApproved && e.source != ExpenseSource.outside)
        e.source == ExpenseSource.kassa
            ? 'kassadan · ${e.method.label.toLowerCase()}'
            : 'xodim qo\'lidan',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Row(
          children: [
            CategoryDot(category: category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title.isEmpty ? category.name : e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (statusColor != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Pill(
                        label: e.status.label,
                        color: statusColor,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              fmtSom(e.amount),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: e.isRejected
                    ? context.colorTextSecondary
                    : AppColors.danger,
                decoration: e.isRejected ? TextDecoration.lineThrough : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.expense,
    required this.category,
    required this.isAdmin,
    required this.onApprove,
    required this.onReject,
    required this.onTap,
  });

  final Expense expense;
  final ExpenseCategory category;
  final bool isAdmin;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = expense;
    final at = DateTime.fromMillisecondsSinceEpoch(e.spentAt);
    return AppCard(
      onTap: onTap,
      color: AppColors.warning.withValues(alpha: 0.06),
      borderColor: AppColors.warning.withValues(alpha: 0.5),
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryDot(category: category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title.isEmpty ? category.name : e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${category.name} · ${e.createdByName} · '
                      '${_dateFormat.format(at)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                fmtSom(e.amount),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            e.source == ExpenseSource.hand
                ? 'Xodim qo\'lidagi (kassaga topshirilmagan) puldan to\'lagan'
                : 'Kassadan · ${e.method.label.toLowerCase()}',
            style: theme.textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (e.note.isNotEmpty) Text(e.note, style: theme.textTheme.bodySmall),
          if (isAdmin) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                    ),
                    child: const Text('Rad etish'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onApprove,
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Tasdiqlash'),
                  ),
                ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Boshqaruvchi tasdiqlashini kutmoqda',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpenseDetails extends StatelessWidget {
  const _ExpenseDetails({
    required this.expense,
    required this.category,
    required this.canEdit,
    required this.isAdmin,
    required this.onEdit,
    required this.onMove,
    required this.onDelete,
    required this.onApprove,
    required this.onReject,
  });

  final Expense expense;
  final ExpenseCategory category;
  final bool canEdit;
  final bool isAdmin;
  final VoidCallback onEdit;
  final VoidCallback onMove;
  final VoidCallback onDelete;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = expense;
    final spent = DateTime.fromMillisecondsSinceEpoch(e.spentAt);
    final created = DateTime.fromMillisecondsSinceEpoch(e.createdAt);
    final rows = <(String, String)>[
      ('Kategoriya', category.name),
      ('Sana', dayWithWeekdayLabel(spent)),
      ('Holati', e.status.label),
      (
        'Pul qayerdan',
        e.source == ExpenseSource.kassa
            ? 'Kassadan (${e.method.label.toLowerCase()})'
            : e.source.label,
      ),
      if (e.createdByName.isNotEmpty)
        ('Yozgan', '${e.createdByName} · ${dayLabel(created)}'),
      if (e.decidedByName.isNotEmpty && !e.isPending)
        ('Qaror', e.decidedByName),
      if (e.rejectReason.isNotEmpty) ('Rad etish sababi', e.rejectReason),
      if (e.note.isNotEmpty) ('Izoh', e.note),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryDot(category: category, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    e.title.isEmpty ? category.name : e.title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  fmtSom(e.amount),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: LabelValueRow(label: r.$1, value: r.$2),
              ),
            const SizedBox(height: 14),
            if (isAdmin && e.isPending)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onReject,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger),
                      child: const Text('Rad etish'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onApprove,
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success),
                      child: const Text('Tasdiqlash'),
                    ),
                  ),
                ],
              ),
            if (canEdit) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Tahrirlash'),
                  ),
                  if (isAdmin)
                    OutlinedButton.icon(
                      onPressed: onMove,
                      icon: const Icon(Icons.drive_file_move_outline, size: 18),
                      label: const Text('Kategoriyani o\'zgartirish'),
                    ),
                  OutlinedButton.icon(
                    onPressed: onDelete,
                    style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('O\'chirish'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Qo'shish / tahrirlash
// ---------------------------------------------------------------------------

/// Chiqim qo'shish/tahrirlash oynasi. Kategoriya tanlanishi SHART.
class ExpenseFormSheet extends StatefulWidget {
  const ExpenseFormSheet({
    super.key,
    required this.service,
    required this.categories,
    required this.isAdmin,
    required this.currentUserId,
    required this.currentUserName,
    this.expense,
  });

  final ExpenseService service;
  final List<ExpenseCategory> categories;
  final bool isAdmin;
  final String currentUserId;
  final String currentUserName;
  final Expense? expense;

  @override
  State<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<ExpenseFormSheet> {
  late final _titleCtrl =
      TextEditingController(text: widget.expense?.title ?? '');
  late final _amountCtrl = TextEditingController(
    text: widget.expense == null ? '' : formatAmount(widget.expense!.amount),
  );
  late final _noteCtrl =
      TextEditingController(text: widget.expense?.note ?? '');
  late DateTime _spentAt = widget.expense == null
      ? DateTime.now()
      : DateTime.fromMillisecondsSinceEpoch(widget.expense!.spentAt);

  /// Tanlangan kategoriya id si (bo'sh - "Boshqa"); null - tanlanmagan.
  late String? _categoryId = widget.expense == null
      ? null
      : categoryOf(widget.expense!, widget.categories).id;
  late ExpenseSource _source = _sources.contains(widget.expense?.source)
      ? widget.expense!.source
      : _sources.first;

  /// Boshqaruvchi kassadan yoki kassadan tashqari (o'z cho'ntagidan)
  /// to'lashi mumkin; xodim - kassadan yoki qo'lidagi puldan.
  List<ExpenseSource> get _sources => widget.isAdmin
      ? const [ExpenseSource.kassa, ExpenseSource.outside]
      : const [ExpenseSource.kassa, ExpenseSource.hand];
  late PayMethod _method = widget.expense?.method ?? PayMethod.cash;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.expense != null;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _spentAt,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: 'Chiqim sanasini tanlang',
      cancelText: 'Bekor qilish',
      confirmText: 'Tanlash',
    );
    if (picked != null && mounted) setState(() => _spentAt = picked);
  }

  Future<void> _save() async {
    final amount = som(parseAmount(_amountCtrl.text));
    final categoryId = _categoryId;
    if (categoryId == null) {
      setState(() => _error = 'Kategoriyani tanlang');
      return;
    }
    if (!hasMoney(amount)) {
      setState(() => _error = 'Summani to\'g\'ri kiriting');
      return;
    }
    final category = categoryId.isEmpty
        ? ExpenseCategory.other
        : widget.categories.firstWhere((c) => c.id == categoryId,
            orElse: () => ExpenseCategory.other);
    final title =
        _titleCtrl.text.trim().isEmpty ? category.name : _titleCtrl.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        await widget.service.updateExpense(
          expense: widget.expense!,
          title: title,
          amount: amount,
          spentAt: _spentAt,
          note: _noteCtrl.text,
          categoryId: category.id,
          source: _source,
          method: _method,
          byId: widget.currentUserId,
          byName: widget.currentUserName,
        );
      } else {
        await widget.service.addExpense(
          title: title,
          amount: amount,
          spentAt: _spentAt,
          note: _noteCtrl.text,
          createdBy: widget.currentUserId,
          createdByName: widget.currentUserName,
          categoryId: category.id,
          source: _source,
          method: _method,
          byAdmin: widget.isAdmin,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Saqlab bo\'lmadi. Qayta urining.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = [...widget.categories, ExpenseCategory.other];
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEdit ? 'Chiqimni tahrirlash' : 'Yangi chiqim',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (!widget.isAdmin)
              Text(
                'Boshqaruvchi tasdiqlagach hisobga tushadi',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            Text('Kategoriya', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in all)
                  ChoiceChip(
                    avatar: CircleAvatar(
                      backgroundColor: colorOfCategory(c),
                      radius: 6,
                    ),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() {
                      _categoryId = c.id;
                      _error = null;
                    }),
                  ),
              ],
            ),
            if (widget.categories.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  widget.isAdmin
                      ? 'Kategoriyalarni "Chiqimlar" sahifasining yuqorisidagi '
                          'belgidan qo\'shing.'
                      : 'Boshqaruvchi hali kategoriya yaratmagan.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: const [
                ThousandsInputFormatter(allowDecimal: false),
              ],
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: 'Summa',
                hintText: '0',
                suffixText: 'so\'m',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nima uchun (ixtiyoriy)',
                hintText: 'masalan: Kukun 5 kg',
                prefixIcon: Icon(Icons.label_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
            Text('Pul qayerdan', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ExpenseSource>(
              segments: [
                for (final s in _sources)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {_source},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _source = v.first),
            ),
            if (_source == ExpenseSource.kassa) ...[
              const SizedBox(height: 10),
              SegmentedButton<PayMethod>(
                segments: const [
                  ButtonSegment(
                    value: PayMethod.cash,
                    icon: Icon(Icons.payments_rounded),
                    label: Text('Naqd'),
                  ),
                  ButtonSegment(
                    value: PayMethod.card,
                    icon: Icon(Icons.credit_card_rounded),
                    label: Text('Karta'),
                  ),
                ],
                selected: {_method},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _method = v.first),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              switch (_source) {
                ExpenseSource.kassa => widget.isAdmin
                    ? 'Summa asosiy kassadan ayiriladi.'
                    : 'Tasdiqlangach summa asosiy kassadan ayiriladi.',
                ExpenseSource.hand =>
                  'Tasdiqlangach summa qo\'lingizdagi (kassaga topshirilmagan) '
                      'naqd puldan ayiriladi.',
                ExpenseSource.outside =>
                  'Kassaga ta\'sir qilmaydi - faqat hisobotga tushadi.',
              },
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Sana',
                  prefixIcon: Icon(Icons.event_rounded),
                  suffixIcon: Icon(Icons.calendar_month_rounded),
                ),
                child: Text(_dateFormat.format(_spentAt)),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Izoh (ixtiyoriy)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : Text(_isEdit
                      ? 'Saqlash'
                      : widget.isAdmin
                          ? 'Qo\'shish'
                          : 'Tasdiqlashga yuborish'),
            ),
          ],
        ),
      ),
    );
  }
}
