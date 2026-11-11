import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/item_status.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import '../models/order_status.dart';
import '../models/staff_access.dart';
import '../models/staff_permission.dart';
import '../models/work_section.dart';
import '../screens/orders/order_detail_screen.dart';
import '../services/printer_service.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';
import '../utils/delivery_sort.dart';
import '../utils/order_copy.dart';
import 'order_money_line.dart';
import 'order_note_line.dart';
import 'phone_link.dart';
import 'print_receipt_button.dart';
import 'status_chip.dart';

/// Muddatgacha qolgan (yoki undan o'tib ketgan) kunlar yorlig'i, masalan
/// "4 kun", "Bugun", "-3 kun". Muddat kiritilmagan yoki yetgazib
/// bo'lingan buyurtmalar uchun null.
String? dayBadgeText(Order order) {
  final deadline = order.deadline;
  if (deadline == null || order.status == OrderStatus.yetgazildi) return null;
  final dueDay = startOfDay(DateTime.fromMillisecondsSinceEpoch(deadline));
  final today = startOfDay(DateTime.now());
  final diff = dueDay.difference(today).inDays;
  if (diff == 0) return 'Bugun';
  return '$diff kun';
}

Color dayBadgeColor(BuildContext context, Order order) {
  final deadline = order.deadline;
  if (deadline == null || order.status == OrderStatus.yetgazildi) {
    return context.colorTextSecondary;
  }
  final dueDay = startOfDay(DateTime.fromMillisecondsSinceEpoch(deadline));
  final today = startOfDay(DateTime.now());
  final diff = dueDay.difference(today).inDays;
  if (diff <= 0) return AppColors.danger;
  if (diff <= 1) return AppColors.warning;
  return context.colorTextSecondary;
}

/// Qat'iy o'lchamli bo'lakka eng ko'p kenglik chegarasi.
///
/// Odatda bo'lak o'z o'lchamida chiziladi. Chegaradan oshsa (xodim
/// telefonda shriftni kattalashtirgan yoki raqam uzun) - qatorni yorib
/// chiqish o'rniga mutanosib kichrayadi.
class _Capped extends StatelessWidget {
  const _Capped({required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: child,
      ),
    );
  }
}

/// "QAYTARILGAN" belgisi - sababi bilan.
class _ReturnBadge extends StatelessWidget {
  const _ReturnBadge({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Hali sexga kelmagan bo'lsa - dastavchik borib olishi kerak.
    final label =
        order.isReturnPickup ? 'QAYTARISH - olib kelinadi' : 'QAYTARILGAN';
    final reason = order.returnReason?.trim() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.40)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.assignment_return_rounded,
                size: 14, color: AppColors.danger),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: label,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (reason.isNotEmpty) TextSpan(text: ' · $reason'),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Mijozgacha 2.9 km" belgisi - masofa bo'yicha saralanganda chiqadi.
class _DistanceChip extends StatelessWidget {
  const _DistanceChip({required this.km});

  final double km;

  @override
  Widget build(BuildContext context) {
    // Yaqin manzil ko'zga tashlanib tursin - dastavchik shundan
    // boshlaydi.
    final near = km <= 3;
    final color = near ? AppColors.success : AppColors.primary;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.near_me_rounded, size: 13, color: color),
            const SizedBox(width: 5),
            Text(
              'Mijozgacha ${formatDistance(km)}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Xizmat holatining rangi - ro'yxatda ham, buyurtma ichida ham bir xil.
Color itemStatusColor(BuildContext context, OrderItem item) {
  if (item.isDelivered) return AppColors.statusDelivered;
  switch (item.status) {
    case ItemStatus.yuvilmoqda:
      // Navbatda turgan va yuvilayotgani ajralib turadi.
      return item.isWashStarted
          ? AppColors.statusWashing
          : context.colorTextSecondary;
    case ItemStatus.qadoqlashda:
      return AppColors.statusReadyDelivery;
    case ItemStatus.tayyor:
      return AppColors.statusDelivered;
    case ItemStatus.qaytaYuvildi:
      return AppColors.danger;
  }
}

/// Buyurtmadagi xizmatlarning bosqichlar bo'yicha soni.
///
/// Ro'yxatdagi karta qisqa bo'lishi kerak, shu sabab bu yerda xizmatlar
/// ro'yxati emas, faqat ikonka va son turadi: nechtasi yuvilmoqda,
/// nechtasi qadoqlashda, nechtasi tayyor. To'liq ro'yxat buyurtmaning
/// o'z sahifasida.
class _StageCounts extends StatelessWidget {
  const _StageCounts({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    var washing = 0;
    var packaging = 0;
    var ready = 0;
    for (final item in order.items) {
      if (item.isDelivered) continue;
      switch (item.status) {
        case ItemStatus.yuvilmoqda:
        case ItemStatus.qaytaYuvildi:
          washing++;
        case ItemStatus.qadoqlashda:
          packaging++;
        case ItemStatus.tayyor:
          ready++;
      }
    }

    // Hech bir bosqichda xizmat qolmagan (hammasi topshirilgan yoki
    // umuman yo'q) - shunchaki umumiy son ko'rsatiladi.
    if (washing == 0 && packaging == 0 && ready == 0) {
      return Text(
        order.items.isEmpty ? 'Xizmatsiz' : '${order.items.length} xizmat',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (washing > 0)
          _StageChip(
            icon: Icons.local_laundry_service_rounded,
            count: washing,
            color: AppColors.statusWashing,
            tooltip: 'Yuvishda',
          ),
        if (packaging > 0)
          _StageChip(
            icon: Icons.inventory_2_rounded,
            count: packaging,
            color: AppColors.statusReadyDelivery,
            tooltip: 'Qadoqlashda',
          ),
        if (ready > 0)
          _StageChip(
            icon: Icons.check_circle_rounded,
            count: ready,
            color: AppColors.statusDelivered,
            tooltip: 'Tayyor',
          ),
      ],
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({
    required this.icon,
    required this.count,
    required this.color,
    required this.tooltip,
  });

  final IconData icon;
  final int count;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(left: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Buyurtma matnini buferga nusxa oladigan tugma - mijozga yuborish
/// uchun tayyor ro'yxat (qarang: [orderClipboardText]).
class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.order});

  final Order order;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    // Birinchi qatordagi nom - filial chekidagi sarlavha (bo'lsa).
    final settings = await PrinterService.instance.receiptSettings();
    await Clipboard.setData(ClipboardData(
      text: orderClipboardText(order, title: settings.title ?? ''),
    ));
    messenger.showSnackBar(
      SnackBar(
        content: Text('${order.code} nusxa olindi'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Nusxa olish',
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon:
          Icon(Icons.copy_rounded, size: 17, color: context.colorTextSecondary),
      onPressed: () => _copy(context),
    );
  }
}

/// Ro'yxatlarda ko'rsatiladigan qisqa buyurtma kartasi: ID, muddat,
/// mijoz ismi, manzil va telefon raqami. Raqam ustiga bosilsa telefon
/// ilovasi ochiladi, kartaning qolgan qismiga bosilsa to'liq
/// [OrderDetailScreen] ochiladi.
class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
    this.distanceKm,
    this.accessory,
    this.footer,
  });

  final Order order;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Karta qaysi bo'limda ko'rsatilyapti - buyurtma ochilganda faqat shu
  /// bo'limga tegishli amallar ko'rsatilishi uchun uzatiladi.
  final WorkSection? section;

  /// Xodimdan mijozgacha bo'lgan masofa. Faqat "Masofa" tartibi
  /// tanlanganda va manzil saqlangan bo'lsa beriladi.
  final double? distanceKm;

  /// Bo'limga xos qo'shimcha belgi (masalan omborxonada necha kun
  /// turgani) - sarlavha ostida chiqadi.
  final Widget? accessory;

  /// Kartaning eng pastidagi qo'shimcha qism - masalan bosh sahifa
  /// ro'yxatlarida buyurtmaning shu ro'yxatga tegishli xizmatlari.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dayText = dayBadgeText(order);
    // Raqam belgisining rangi buyurtma holatini bir qarashda bildiradi.
    final accent = order.wasReturned && !order.isCancelled
        ? AppColors.danger
        : statusColor(order.status);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: context.softShadow,
      ),
      child: Material(
        color: context.colorSurface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: context.colorBorder),
        ),
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OrderDetailScreen(
                orderId: order.id,
                currentUserId: currentUserId,
                currentUserName: currentUserName,
                access: access,
                section: section,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Raqam va muddat belgisiga eng ko'p kenglik chegarasi
                    // qo'yilgan: joy tor bo'lganda (katta shrift yoki uzun
                    // ID) kichrayadi - qator hech qachon kartadan chiqmaydi.
                    _Capped(
                      maxWidth: 86,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          order.code,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        order.customerName,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (dayText != null)
                      _Capped(
                        maxWidth: 78,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: dayBadgeColor(context, order)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.schedule_rounded,
                                  size: 12,
                                  color: dayBadgeColor(context, order)),
                              const SizedBox(width: 3),
                              Text(
                                dayText,
                                style: TextStyle(
                                  color: dayBadgeColor(context, order),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    _CopyButton(order: order),
                    // Chek faqat yetkazib bo'lingandan keyin va vakolat
                    // berilgan xodimda ma'noli.
                    if (PrintReceiptButton.isAvailableFor(order, access))
                      PrintReceiptButton(order: order),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Qaytarilgan buyurtma darhol ko'zga tashlanishi
                      // kerak: u oddiy ish emas, sifat muammosini tuzatish.
                      if (order.wasReturned && !order.isCancelled) ...[
                        const SizedBox(height: 8),
                        _ReturnBadge(order: order),
                      ],
                      if (order.isCancelled && order.cancelReason != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.block_rounded,
                                size: 14, color: AppColors.danger),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Bekor qilindi: ${order.cancelReason}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (distanceKm != null) ...[
                        const SizedBox(height: 8),
                        _DistanceChip(km: distanceKm!),
                      ],
                      if (accessory != null) ...[
                        const SizedBox(height: 8),
                        accessory!,
                      ],
                      // Izoh yopiq ro'yxatda emas, kartaning o'zida
                      // ko'rinadi - xodim uni ochmasdan ham o'qishi kerak.
                      if (OrderNoteLine.hasNote(order)) ...[
                        const SizedBox(height: 8),
                        OrderNoteLine(order: order),
                      ],
                      if (order.address.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.location_on_outlined,
                                size: 15, color: context.colorTextSecondary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                order.address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (OrderMoneyLine.hasSomethingToShow(order)) ...[
                        const SizedBox(height: 6),
                        OrderMoneyLine(order: order),
                      ],
                      const SizedBox(height: 10),
                      Divider(height: 1, color: context.colorBorder),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          // Raqam qolgan bo'sh joyni to'liq egallaydi -
                          // shu sabab to'liq ko'rinadi.
                          Expanded(
                            child: PhoneLink(
                              phone: order.customerPhone,
                              masked: !access.can(StaffPermission.viewPhone),
                              iconSize: 14,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 6),
                          // Xizmatlar ro'yxati emas - faqat bosqich
                          // ikonkasi va soni. To'liq ro'yxat buyurtma ichida.
                          _StageCounts(order: order),
                          const SizedBox(width: 8),
                          _Capped(
                            maxWidth: 96,
                            child:
                                StatusChip(status: order.status, compact: true),
                          ),
                        ],
                      ),
                      if (footer != null) ...[
                        const SizedBox(height: 10),
                        footer!,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
