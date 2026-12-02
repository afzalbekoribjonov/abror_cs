import 'package:flutter/material.dart';

import '../../models/finance.dart';
import '../../services/finance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/date_utils.dart';
import '../../utils/number_format.dart';
import '../../widgets/money_form_sheet.dart';
import '../../widgets/ui_kit.dart';

/// Boshqaruvchining moliyaviy amallari - avans so'rovini tasdiqlash/rad
/// etish, kassani nolga tushirish va kirim qo'shish. Kassa sahifasi ham,
/// bosh sahifa ham shu bitta joydan foydalanadi.
class FinanceActions {
  FinanceActions({
    required this.adminId,
    required this.adminName,
    FinanceService? service,
  }) : _service = service;

  final String adminId;
  final String adminName;
  final FinanceService? _service;

  FinanceService get service => _service ?? FinanceService();

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  /// Avans uchun oy tanlovi: joriy oy va o'tgan oy.
  static List<DateTime> advanceMonths(DateTime now) => [
        DateTime(now.year, now.month),
        DateTime(now.year, now.month - 1),
      ];

  Future<void> approveAdvance(
    BuildContext context,
    AdvanceRequest request, {
    KassaBalance? kassa,
  }) async {
    final now = DateTime.now();
    final result = await showMoneyFormSheet(
      context,
      title: 'Avans berish',
      subtitle: '${request.employeeName} · so\'radi ${fmtSom(request.amount)}'
          '${request.note.isEmpty ? '' : '\n"${request.note}"'}',
      confirmLabel: 'Avans berildi',
      icon: Icons.volunteer_activism_rounded,
      color: AppColors.success,
      initialAmount: request.amount,
      askMethod: true,
      months: advanceMonths(now),
      noteLabel: 'Izoh',
      warning: kassa == null
          ? 'Summa asosiy kassadan ayiriladi va xodimning tanlangan oydagi '
              'oyligidan ushlab qolinadi.'
          : 'Kassada: naqd ${fmtSom(kassa.cash)}, karta '
              '${fmtSom(kassa.card)}. Summa kassadan ayiriladi va xodimning '
              'tanlangan oydagi oyligidan ushlab qolinadi.',
    );
    if (result == null || !context.mounted) return;
    try {
      await service.approveRequest(
        request,
        amount: result.amount,
        method: result.method,
        month: result.month ?? DateTime(now.year, now.month),
        byId: adminId,
        byName: adminName,
      );
      if (context.mounted) {
        _toast(context,
            '${request.employeeName}ga ${fmtSom(result.amount)} avans berildi');
      }
    } catch (e) {
      if (context.mounted) _toast(context, 'Saqlab bo\'lmadi: $e');
    }
  }

  Future<void> rejectAdvance(BuildContext context, AdvanceRequest request) async {
    final reason = await showConfirmWithNote(
      context,
      title: 'Avansni rad etish',
      message: '${request.employeeName} so\'ragan ${fmtSom(request.amount)} '
          'avans rad etiladi. Xodim buni o\'z sahifasida ko\'radi.',
      confirmLabel: 'Rad etish',
    );
    if (reason == null || !context.mounted) return;
    await service.rejectRequest(
      request,
      byId: adminId,
      byName: adminName,
      reason: reason,
    );
  }

  /// Kassani nolga tushirish - albatta tasdiq bilan.
  Future<void> resetKassa(BuildContext context, KassaBalance kassa) async {
    if (kassa.cash == 0 && kassa.card == 0) {
      _toast(context, 'Kassa allaqachon bo\'sh');
      return;
    }
    final note = await showConfirmWithNote(
      context,
      title: 'Kassani 0 ga tushirish',
      message: 'Kassadagi ${fmtSom(kassa.total)} (naqd '
          '${fmtSom(kassa.cash)}, karta ${fmtSom(kassa.card)}) olib '
          'ketilgan deb belgilanadi va kassa 0 dan boshlanadi. Bu kassa '
          'tarixida saqlanib qoladi.',
      confirmLabel: '0 ga tushirish',
      noteLabel: 'Izoh (masalan: bankka topshirildi)',
    );
    if (note == null || !context.mounted) return;
    try {
      final taken = await service.resetKassa(
        byId: adminId,
        byName: adminName,
        note: note,
      );
      if (context.mounted) {
        _toast(context, 'Kassa 0 ga tushirildi · ${fmtSom(taken.total)}');
      }
    } catch (e) {
      if (context.mounted) _toast(context, 'Bajarib bo\'lmadi: $e');
    }
  }

  Future<void> addIncome(BuildContext context) async {
    final result = await showMoneyFormSheet(
      context,
      title: 'Kassaga kirim',
      subtitle: 'Masalan: kassadagi boshlang\'ich qoldiq',
      confirmLabel: 'Kassaga qo\'shish',
      icon: Icons.add_card_rounded,
      color: AppColors.success,
      askMethod: true,
      noteRequired: true,
      noteLabel: 'Izoh',
      noteHint: 'Pul qayerdan keldi',
    );
    if (result == null || !context.mounted) return;
    final s = FinanceService.split(result.method, result.amount);
    await service.addIncome(
      cash: s.cash,
      card: s.card,
      note: result.note,
      byId: adminId,
      byName: adminName,
    );
  }
}

/// Avans so'rovi kartasi (boshqaruvchi uchun) - tasdiqlash va rad etish
/// tugmalari bilan.
class AdvanceRequestCard extends StatelessWidget {
  const AdvanceRequestCard({
    super.key,
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final AdvanceRequest request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = DateTime.fromMillisecondsSinceEpoch(request.createdAt);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.statusReadyDelivery.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: AppColors.statusReadyDelivery.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: request.employeeName, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.employeeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      'Avans so\'radi · ${dayLabel(at)}, ${timeLabel(at)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    fmtSom(request.amount),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.statusReadyDelivery,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (request.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: context.colorSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                request.note,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  child: const Text('Rad etish'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onApprove,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Berish'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
