import 'package:flutter/material.dart';

import '../../models/cash.dart';
import '../../services/cash_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/number_format.dart';
import '../../widgets/cash_widgets.dart';

/// Boshqaruvchining kassa amallari - bosh sahifada ham, "Kassa"
/// ekranida ham bir xil ishlaydi.
class CashActions {
  const CashActions({required this.adminId, required this.adminName});

  final String adminId;
  final String adminName;

  /// Xodimning so'rovini tasdiqlash - pul qo'lga olindi.
  Future<void> confirm(BuildContext context, Handover handover) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulni oldingizmi?'),
        content: Text(
          '${handover.employeeName.isEmpty ? 'Xodim' : handover.employeeName}'
          'dan ${fmtSom(handover.total)} qabul qilindi deb belgilanadi va '
          "shu summa uning hisobidan ayirilib, asosiy kassaga qo'shiladi.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ha, oldim'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await CashService().confirm(
      handover,
      adminId: adminId,
      adminName: adminName,
    );
    messenger.showSnackBar(
      SnackBar(
          content: Text('${fmtSom(handover.total)} kassaga qabul qilindi')),
    );
  }

  Future<void> reject(BuildContext context, Handover handover) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So\'rovni rad etish'),
        content: TextField(
          controller: reasonCtrl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Sabab (ixtiyoriy)',
            hintText: 'masalan: summa mos emas',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Rad etish'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text;
    reasonCtrl.dispose();
    if (ok != true) return;
    await CashService().reject(
      handover,
      adminId: adminId,
      adminName: adminName,
      reason: reason,
    );
  }

  /// So'rovsiz - boshqaruvchi xodimdan pulni o'zi qabul qilib oladi.
  Future<void> receive(
    BuildContext context, {
    required CashBalance balance,
    required String employeeName,
  }) async {
    final amounts = await showCashAmountSheet(
      context,
      title: '$employeeName - pulni qabul qilish',
      confirmLabel: 'Qabul qilindi',
      balance: balance,
    );
    if (amounts == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await CashService().receiveDirect(
      employeeId: balance.employeeId,
      employeeName: employeeName,
      cash: amounts.cash,
      card: amounts.card,
      adminId: adminId,
      adminName: adminName,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
            '${fmtSom(amounts.cash + amounts.card)} kassaga qabul qilindi'),
      ),
    );
  }
}
