import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/order_status.dart';
import '../models/staff_access.dart';
import '../models/staff_permission.dart';
import '../screens/settings/printer_settings_screen.dart';
import '../services/printer_service.dart';
import '../theme/app_colors.dart';

/// Yetkazib bo'lingan buyurtma uchun chek chop etish tugmasi.
///
/// Printer hali tanlanmagan bo'lsa - avval tanlash ekrani ochiladi,
/// so'ng chop etish o'zi davom etadi.
class PrintReceiptButton extends StatefulWidget {
  const PrintReceiptButton({
    super.key,
    required this.order,
    this.compact = true,
  });

  final Order order;

  /// true - kartadagi kichik ikonka, false - to'liq kenglikdagi tugma.
  final bool compact;

  /// Chek chop etish mumkinmi.
  ///
  /// Chek narxlar aniq bo'lgandan keyin ma'noli bo'ladi, shu sabab u
  /// uch holatda chiqariladi:
  ///
  ///  * **Yetgazildi** - yakuniy chek;
  ///  * **Yetgazishga tayyor** - topshirishdan oldin mijozga beriladi;
  ///  * **Deyarli tayyor** - tayyor qismini topshirishda.
  ///
  /// Bularning ustiga xodimda "Chek chiqarish" vakolati bo'lishi shart -
  /// aks holda tugma umuman ko'rsatilmaydi.
  static bool isAvailableFor(Order order, StaffAccess access) {
    if (!access.can(StaffPermission.printReceipt)) return false;
    if (order.isCancelled) return false;
    return order.status == OrderStatus.yetgazildi ||
        order.isReadyToHandOver ||
        order.isPartlyReady;
  }

  @override
  State<PrintReceiptButton> createState() => _PrintReceiptButtonState();
}

class _PrintReceiptButtonState extends State<PrintReceiptButton> {
  bool _busy = false;

  Future<void> _print() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      var outcome = await PrinterService.instance.printReceipt(widget.order);

      // Printer tanlanmagan bo'lsa - tanlab olamiz va qaytadan urinamiz.
      if (outcome == PrintOutcome.noPrinterSelected) {
        if (!mounted) return;
        final selected = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => const PrinterSettingsScreen()),
        );
        if (selected != true || !mounted) return;
        outcome = await PrinterService.instance.printReceipt(widget.order);
      }

      messenger.showSnackBar(
        SnackBar(
          content: Text(outcome.message),
          backgroundColor:
              outcome == PrintOutcome.ok ? AppColors.success : AppColors.danger,
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return IconButton(
        tooltip: 'Chek chiqarish',
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        icon: _busy
            ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(Icons.print_rounded,
                size: 18, color: context.colorTextSecondary),
        onPressed: _busy ? null : _print,
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _busy ? null : _print,
        icon: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.print_rounded, size: 18),
        label: Text(_busy ? 'Chop etilmoqda...' : 'Chek chiqarish'),
      ),
    );
  }
}
