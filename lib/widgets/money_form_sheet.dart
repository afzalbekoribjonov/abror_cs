import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/finance.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';
import '../utils/money.dart';
import '../utils/number_format.dart';

/// Pul kiritish oynasi natijasi.
class MoneyFormResult {
  const MoneyFormResult({
    required this.amount,
    required this.method,
    required this.note,
    this.month,
  });

  final double amount;
  final PayMethod method;
  final String note;

  /// Oy tanlovi bo'lgan bo'lsa - tanlangan oyning 1-kuni.
  final DateTime? month;
}

/// Summa (+ to'lov usuli, oy va izoh) kiritish oynasi - avans so'rash va
/// berish, bonus, jarima, oylik to'lash, kassaga kirim uchun yagona
/// ko'rinish.
Future<MoneyFormResult?> showMoneyFormSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required String confirmLabel,
  IconData icon = Icons.payments_rounded,
  Color color = AppColors.primary,
  double? initialAmount,
  double? maxAmount,
  String? maxHint,
  bool askMethod = false,
  PayMethod initialMethod = PayMethod.cash,
  List<DateTime> months = const [],
  DateTime? initialMonth,
  String noteLabel = 'Izoh',
  String? noteHint,
  bool noteRequired = false,
  bool allowZero = false,
  String? warning,
}) {
  return showModalBottomSheet<MoneyFormResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _MoneyFormSheet(
      title: title,
      subtitle: subtitle,
      confirmLabel: confirmLabel,
      icon: icon,
      color: color,
      initialAmount: initialAmount,
      maxAmount: maxAmount,
      maxHint: maxHint,
      askMethod: askMethod,
      initialMethod: initialMethod,
      months: months,
      initialMonth: initialMonth,
      noteLabel: noteLabel,
      noteHint: noteHint,
      noteRequired: noteRequired,
      allowZero: allowZero,
      warning: warning,
    ),
  );
}

class _MoneyFormSheet extends StatefulWidget {
  const _MoneyFormSheet({
    required this.title,
    required this.subtitle,
    required this.confirmLabel,
    required this.icon,
    required this.color,
    required this.initialAmount,
    required this.maxAmount,
    required this.maxHint,
    required this.askMethod,
    required this.initialMethod,
    required this.months,
    required this.initialMonth,
    required this.noteLabel,
    required this.noteHint,
    required this.noteRequired,
    this.allowZero = false,
    required this.warning,
  });

  final String title;
  final String? subtitle;
  final String confirmLabel;
  final IconData icon;
  final Color color;
  final double? initialAmount;
  final double? maxAmount;
  final String? maxHint;
  final bool askMethod;
  final PayMethod initialMethod;
  final List<DateTime> months;
  final DateTime? initialMonth;
  final String noteLabel;
  final String? noteHint;
  final bool noteRequired;

  /// 0 kiritish mumkin (masalan qat'iy oylikni olib tashlash).
  final bool allowZero;
  final String? warning;

  @override
  State<_MoneyFormSheet> createState() => _MoneyFormSheetState();
}

class _MoneyFormSheetState extends State<_MoneyFormSheet> {
  late final _amountCtrl = TextEditingController(
    text: (widget.initialAmount ?? 0) > 0
        ? formatAmount(widget.initialAmount!)
        : '',
  );
  final _noteCtrl = TextEditingController();
  late PayMethod _method = widget.initialMethod;
  late DateTime? _month = widget.initialMonth ??
      (widget.months.isEmpty ? null : widget.months.first);
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = som(parseAmount(_amountCtrl.text));
    final note = _noteCtrl.text.trim();
    String? error;
    if (!hasMoney(amount) && !(widget.allowZero && amount == 0)) {
      error = 'Summani kiriting';
    } else if (widget.maxAmount != null && amount > som(widget.maxAmount!)) {
      error = 'Summa ${fmtSom(widget.maxAmount!)} dan oshmasin';
    } else if (widget.noteRequired && note.isEmpty) {
      error = '${widget.noteLabel} yozilishi shart';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(MoneyFormResult(
      amount: amount,
      method: _method,
      note: note,
      month: _month,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(widget.icon, color: widget.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    if (widget.subtitle != null)
                      Text(widget.subtitle!, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [
              ThousandsInputFormatter(allowDecimal: false),
            ],
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              labelText: 'Summa',
              hintText: '0',
              suffixText: 'so\'m',
              helperText: widget.maxHint,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (widget.askMethod) ...[
            const SizedBox(height: 14),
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
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
          ],
          if (widget.months.length > 1) ...[
            const SizedBox(height: 16),
            Text('Qaysi oy hisobiga', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in widget.months)
                  ChoiceChip(
                    label: Text(monthLabel(m)),
                    selected: _month != null &&
                        _month!.year == m.year &&
                        _month!.month == m.month,
                    onSelected: (_) => setState(() => _month = m),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            minLines: 1,
            maxLength: 200,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            decoration: InputDecoration(
              labelText: widget.noteRequired
                  ? widget.noteLabel
                  : '${widget.noteLabel} (ixtiyoriy)',
              hintText: widget.noteHint,
              counterText: '',
            ),
          ),
          if (widget.warning != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 18, color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child:
                      Text(widget.warning!, style: theme.textTheme.bodySmall),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!,
                style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _submit,
            style: FilledButton.styleFrom(backgroundColor: widget.color),
            icon: const Icon(Icons.check_rounded),
            label: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}

/// Tasdiqlash oynasi (ixtiyoriy izoh bilan). null - bekor qilindi.
Future<String?> showConfirmWithNote(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  Color color = AppColors.danger,
  String noteLabel = 'Sabab (ixtiyoriy)',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NoteDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      color: color,
      noteLabel: noteLabel,
    ),
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.color,
    required this.noteLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final Color color;
  final String noteLabel;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.message),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: widget.noteLabel),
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
          style: FilledButton.styleFrom(backgroundColor: widget.color),
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
