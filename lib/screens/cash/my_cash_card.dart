import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../services/cash_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/number_format.dart';
import '../../widgets/cash_widgets.dart';

/// Xodimning qo'lidagi pul va kassaga topshirish.
///
/// Mijozdan olingan har bir so'm (naqd ham, karta ham) shu yerda yig'ilib
/// boradi va boshqaruvchi topshirishni tasdiqlaganda ayiriladi.
class MyCashCard extends StatefulWidget {
  const MyCashCard({
    super.key,
    required this.employeeId,
    required this.employeeName,
  });

  final String employeeId;
  final String employeeName;

  @override
  State<MyCashCard> createState() => _MyCashCardState();
}

class _MyCashCardState extends State<MyCashCard> {
  final _service = CashService();
  StreamSubscription<CashBalance>? _balanceSub;
  StreamSubscription<List<Handover>>? _historySub;

  CashBalance? _balance;
  List<Handover> _history = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _balanceSub = _service.streamBalance(widget.employeeId).listen(
          (b) => setState(() => _balance = b),
          onError: (_) {},
        );
    _historySub =
        _service.streamHandoversOf(widget.employeeId, limit: 10).listen(
              (h) => setState(() => _history = h),
              onError: (_) {},
            );
  }

  @override
  void dispose() {
    _balanceSub?.cancel();
    _historySub?.cancel();
    super.dispose();
  }

  Handover? get _pending {
    for (final h in _history) {
      if (h.isPending) return h;
    }
    return null;
  }

  Future<void> _request(CashBalance balance) async {
    final amounts = await showCashAmountSheet(
      context,
      title: 'Kassaga topshirish',
      confirmLabel: 'So\'rov yuborish',
      balance: balance,
    );
    if (amounts == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.requestHandover(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        cash: amounts.cash,
        card: amounts.card,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('So\'rov yuborildi. Boshqaruvchi tasdiqlashini kuting.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(Handover pending) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So\'rovni bekor qilish'),
        content: const Text('Kassaga topshirish so\'rovi qaytarib olinadi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Bekor qilish'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _service.cancelRequest(pending);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balance = _balance ?? CashBalance.empty(widget.employeeId);
    final pending = _pending;
    final history = _history.where((h) => !h.isPending).take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: AppColors.brandGradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Qo\'limdagi pul',
                style:
                    theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: 2),
              Text(
                _balance == null ? '...' : fmtSom(balance.total),
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              CashSplit(cash: balance.cash, card: balance.card, onDark: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (pending != null)
          HandoverTile(
            handover: pending,
            trailing: TextButton(
              onPressed: () => _cancel(pending),
              child: const Text('Bekor qilish'),
            ),
          )
        else
          FilledButton.icon(
            onPressed: _busy || !balance.hasMoneyInHand
                ? null
                : () => _request(balance),
            icon: const Icon(Icons.outbox_rounded),
            label: const Text('Kassaga topshirish'),
          ),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Oxirgi topshirishlar', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final h in history) ...[
            HandoverTile(handover: h),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}
