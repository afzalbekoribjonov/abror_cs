import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/item_status.dart';
import '../../models/measure_unit.dart';
import '../../models/order.dart';
import '../../models/order_history_entry.dart';
import '../../models/order_item.dart';
import '../../models/order_payment.dart';
import '../../models/order_status.dart';
import '../../models/product.dart';
import '../../models/comment.dart';
import '../../models/employee.dart';
import '../../models/staff_access.dart';
import '../../models/staff_permission.dart';
import '../../models/work_section.dart';
import '../../services/employee_service.dart';
import '../../services/location_service.dart';
import '../../services/order_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/customer_history.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/driver_suggestion.dart';
import '../../utils/number_format.dart';
import '../../utils/order_sections.dart';
import '../../services/photo_service.dart';
import '../../widgets/item_photos_sheet.dart';
import '../../widgets/customer_location_builder.dart';
import '../../widgets/edit_order_sheet.dart';
import '../../widgets/item_measurement_form.dart';
import '../../widgets/order_card.dart'
    show dayBadgeColor, dayBadgeText, itemStatusColor;
import '../../widgets/payment_dialog.dart';
import '../../widgets/order_money_line.dart';
import '../../widgets/order_note_line.dart';
import '../../widgets/partial_delivery_sheet.dart';
import '../../widgets/phone_link.dart';
import '../../widgets/print_receipt_button.dart';
import '../../widgets/return_order_sheet.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/take_payment_sheet.dart';
import '../../widgets/stream_error_view.dart';
import '../dispatch/driver_picker.dart';
import '../new_order/cart_line.dart';
import '../new_order/product_picker_sheet.dart';

final _timeFormat = DateFormat('dd.MM.yyyy, HH:mm');
final _dateFormat = DateFormat('dd.MM.yyyy');

String _statusLabel(String? key) {
  if (key == null) return '—';
  for (final s in OrderStatus.values) {
    if (s.key == key) return s.label;
  }
  return key;
}

String _itemStatusLabel(String? key) {
  if (key == null) return '—';
  for (final s in ItemStatus.values) {
    if (s.key == key) return s.label;
  }
  return key;
}

ItemStatus? _tryItemStatus(String? key) {
  if (key == null) return null;
  for (final s in ItemStatus.values) {
    if (s.key == key) return s;
  }
  return null;
}

/// Kim olib keladi / kim yetkazadi. Nazorat va boshqaruvchi shu yerdan
/// almashtira oladi.
class _DriverCard extends StatelessWidget {
  const _DriverCard({
    required this.order,
    required this.stages,
    this.onChange,
  });

  final Order order;
  final List<DriverStage> stages;

  /// Bosqich uchun almashtirish amali - null bo'lsa tugma chiqmaydi.
  final VoidCallback? Function(DriverStage stage)? onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 9, 8, 9),
        child: Column(
          children: [
            for (final (i, stage) in stages.indexed) ...[
              if (i > 0) const Divider(height: 14),
              Row(
                children: [
                  Icon(
                    stage == DriverStage.pickup
                        ? Icons.move_to_inbox_rounded
                        : Icons.local_shipping_rounded,
                    size: 18,
                    color: context.colorTextSecondary,
                  ),
                  const SizedBox(width: 9),
                  Text(stage.role, style: theme.textTheme.bodyMedium),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DriverPill(order: order, stage: stage),
                    ),
                  ),
                  if (onChange?.call(stage) case final action?)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: action,
                      child: Text(driverIdOf(order, stage).isEmpty
                          ? 'Biriktirish'
                          : 'O\'zgartirish'),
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

/// Bitta tarix yozuvining ko'rinishi: ikonka, rang va inson tiliga
/// o'girilgan tavsif.
class _HistoryVisual {
  const _HistoryVisual(this.icon, this.color, this.text);
  final IconData icon;
  final Color color;
  final String text;
}

_HistoryVisual _historyVisual(OrderHistoryEntry h) {
  switch (h.type) {
    case 'order_created':
      return _HistoryVisual(
        Icons.note_add_rounded,
        AppColors.primary,
        'Buyurtma yaratildi (${_statusLabel(h.toStatus)})',
      );
    case 'item_status_changed':
      final product = h.itemProductName ?? 'Xizmat';
      final reason = h.note != null ? ' — sabab: ${h.note}' : '';
      // Asosiy o'tishlar ish nomi bilan ("yuvildi", "qadoqlandi") -
      // kim bajargani yozuvning o'zida ko'rinadi.
      switch (_tryItemStatus(h.toStatus)) {
        case ItemStatus.qadoqlashda:
          return _HistoryVisual(Icons.local_laundry_service_rounded,
              AppColors.statusWashing, '$product yuvildi');
        case ItemStatus.tayyor:
          return _HistoryVisual(Icons.check_circle_rounded,
              AppColors.statusDelivered, '$product qadoqlandi');
        case ItemStatus.qaytaYuvildi:
          return _HistoryVisual(Icons.replay_rounded, AppColors.danger,
              '$product qayta yuvishga qaytarildi$reason');
        case ItemStatus.yuvilmoqda:
        case null:
          return _HistoryVisual(
            Icons.swap_horiz_rounded,
            AppColors.statusReadyDelivery,
            '$product: ${_itemStatusLabel(h.fromStatus)} → '
            '${_itemStatusLabel(h.toStatus)}$reason',
          );
      }
    case 'item_wash_started':
      // Eski yozuv: ilgari "yuvish boshlandi" alohida bosqich edi.
      return _HistoryVisual(
        Icons.local_laundry_service_rounded,
        AppColors.statusWashing,
        '${h.itemProductName ?? 'Xizmat'}: yuvish boshlandi',
      );
    case 'item_updated':
      return _HistoryVisual(
        Icons.edit_rounded,
        AppColors.warning,
        '${h.itemProductName ?? 'Xizmat'} yangilandi'
        '${h.note != null ? ': ${h.note}' : ''}',
      );
    case 'driver_assigned':
      return _HistoryVisual(
        Icons.assignment_ind_rounded,
        AppColors.primary,
        h.note ?? 'Dastavchi biriktirildi',
      );
    default:
      if (h.note != null) {
        return _HistoryVisual(
            Icons.local_shipping_rounded, AppColors.statusDelivered, h.note!);
      }
      return _HistoryVisual(
        Icons.swap_horiz_rounded,
        AppColors.statusReadyDelivery,
        '${_statusLabel(h.fromStatus)} → ${_statusLabel(h.toStatus)}',
      );
  }
}

/// Buyurtmaning to'liq ko'rinishi. Jonli stream orqali ishlaydi.
///
/// Amallar ikki bosqichda cheklanadi: xodimda tegishli bo'lim vakolati
/// bo'lishi VA buyurtma aynan o'sha bo'limdan ochilgan bo'lishi shart
/// (qarang: [StaffAccess.canActIn]). Vakolat bo'lmasa tugmalar umuman
/// ko'rsatilmaydi - ekran faqat ko'rish rejimida ochiladi.
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({
    super.key,
    required this.orderId,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
    this.section,
  });

  final int orderId;
  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  /// Buyurtma qaysi bo'limdan ochilgani. null bo'lsa (masalan boshqaruv
  /// paneli yoki hisobot ekranidan) - faqat ko'rish rejimi (admin bundan
  /// mustasno, unga barcha amallar ochiq).
  final WorkSection? section;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final _service = OrderService();
  // Bir marta yaratilib saqlanadi - build() ichida chaqirilsa, mahalliy
  // setState() yangi Stream obyekti hosil qilib, ekranni "waiting" holatiga
  // qaytarib yuborardi.
  late final _orderStream = _service.streamOrder(widget.orderId);
  bool _commentsOpen = false;
  bool _historyOpen = false;
  final _commentCtrl = TextEditingController();
  bool _sendingComment = false;
  bool _busy = false;

  /// Admin qilgan o'zgarish tarixda "Admin" deb ko'rinadi.
  String get _byName =>
      widget.access.isAdmin ? 'Admin' : widget.currentUserName;

  bool get _isAdmin => widget.access.isAdmin;

  /// Yuvish bo'limidagi ishlar (xizmat qo'shish, o'lchash, qadoqlashga
  /// o'tkazish) shu bo'limdan turibgina bajariladi.
  bool get _canWashHere =>
      widget.access.canActIn(widget.section, WorkSection.yuvish);

  bool get _canPackageHere =>
      widget.access.canActIn(widget.section, WorkSection.qadoqlash);

  /// Transport amallari (olib kelish, yo'lga chiqish, topshirish,
  /// qaytarib olish) FAQAT Yetgazma bo'limidan bajariladi.
  ///
  /// Bu qoida boshqaruvchiga ham tegishli: Yuvish yoki Qadoqlash
  /// bo'limidan turib tayyor xizmatni topshirib yuborish mumkin emas,
  /// aks holda kim topshirgani va pul kimda qolgani chalkashardi.
  ///
  /// Oddiy dastavchi faqat o'ziga biriktirilgan buyurtma bilan ishlaydi.
  bool _canTransport(Order order) {
    if (widget.section != WorkSection.yetgazma) return false;
    if (_isAdmin) return true;
    return widget.access.has(WorkSection.yetgazma) &&
        canSeeTransportPart(order, widget.access, widget.currentUserId);
  }

  /// Dastavchi biriktirish - boshqaruvchi va Nazorat xodimi.
  bool get _canAssignDrivers =>
      _isAdmin || widget.access.has(WorkSection.nazorat);

  /// Buyurtmaning qaysi bosqichlari uchun dastavchi ko'rsatiladi: hozirgi
  /// bosqich va oldin biriktirilganlari.
  List<DriverStage> _driverStages(Order order) {
    if (order.isCancelled) return const [];
    final visible = _isAdmin ||
        seesAllTransport(widget.access) ||
        widget.section == WorkSection.yetgazma;
    if (!visible) return const [];
    return [
      if (order.status == OrderStatus.olibKelish ||
          order.pickupDriverName.isNotEmpty)
        DriverStage.pickup,
      // O'zi kelgan mijozga dastavchi shart emas - lekin Nazorat xohlasa
      // biriktira oladi.
      if ((isDeliveryStage(order) && (!isWalkIn(order) || _canAssignDrivers)) ||
          order.deliveryDriverName.isNotEmpty)
        DriverStage.delivery,
    ];
  }

  /// Shu bosqich hozir faolmi - faqat shunda dastavchini almashtirish
  /// mumkin.
  bool _stageIsActive(Order order, DriverStage stage) =>
      stage == DriverStage.pickup
          ? order.status == OrderStatus.olibKelish
          : isDeliveryStage(order);

  Future<void> _assignDriver(Order order, DriverStage stage) async {
    setState(() => _busy = true);
    List<Order> orders = const [];
    var employees = const <Employee>[];
    try {
      // Dastavchilarning yuklamasini ko'rsatish uchun - ikkalasi ham
      // odatda keshda bor, shu sabab bir zumda keladi.
      final results = await Future.wait([
        _service.streamActiveOrders().first,
        EmployeeService().streamEmployees().first,
      ]).timeout(const Duration(seconds: 6));
      orders = results[0] as List<Order>;
      employees = results[1] as List<Employee>;
    } catch (_) {
      // Yuklama ko'rinmasa ham biriktirish ishlayveradi.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (employees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Xodimlar ro\'yxatini yuklab bo\'lmadi')));
      return;
    }
    final drivers = driversOf(employees);
    final choice = await showDriverPicker(
      context,
      drivers: drivers,
      orders: orders,
      stage: stage,
      count: 1,
      currentDriverId: driverIdOf(order, stage),
      suggestion: suggestDriver(
        driverIds: [for (final d in drivers) d.id],
        stage: stage,
        activeOrders: orders,
        targets: [order],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.assignDriver(
        orders: [order],
        stage: stage,
        driverId: choice.id,
        driverName: choice.name,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Saqlab bo\'lmadi. Qayta urinib ko\'ring.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Buyurtma ma'lumotlari va xizmatlarini o'zgartirish: buyurtma sexda
  /// bo'lsa Yuvish vakolati bilan, olib kelinayotgan bo'lsa Yetgazma
  /// vakolati bilan.
  bool _canManage(Order order) {
    // Yopilgan buyurtma (yetgazilgan yoki bekor qilingan) qotib qoladi:
    // unga xizmat qo'shib yoki ma'lumotini o'zgartirib bo'lmaydi, aks
    // holda allaqachon hisobga kirgan pul keyin o'zgarib ketardi.
    if (order.status == OrderStatus.yetgazildi || order.isCancelled) {
      return false;
    }
    if (_isAdmin) return true;
    if (order.status.isInWorkshop) return _canWashHere;
    if (order.status == OrderStatus.olibKelish) return _canTransport(order);
    return false;
  }

  /// Xizmat hajmini o'lchash/narxini o'zgartirish - bo'lim vakolatidan
  /// tashqari alohida "O'lchash va narx" huquqi ham talab qilinadi.
  bool _canMeasure(Order order) =>
      _canManage(order) && widget.access.can(StaffPermission.measure);

  /// Mijoz ma'lumotlarini (ism, telefon, manzil, muddat) tahrirlash.
  bool _canEditDetails(Order order) =>
      _canManage(order) && widget.access.can(StaffPermission.editOrder);

  bool get _canDelete => widget.access.can(StaffPermission.deleteOrder);

  bool get _canSeePhone => widget.access.can(StaffPermission.viewPhone);

  /// Izoh yozish vakolati. O'qish hammaga ochiq - faqat yozish cheklanadi.
  bool get _canComment => widget.access.can(StaffPermission.comment);

  /// Xizmatni rasmga olish vakolati.
  bool get _canPhotos =>
      PhotoService.isAvailable && widget.access.can(StaffPermission.photos);

  void _openPhotos(Order order, OrderItem item) => showItemPhotosSheet(
        context,
        orderId: order.id,
        item: item,
        canEdit: _canPhotos,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
      );

  /// Xizmat turini almashtirish va xizmatni o'chirish vakolati.
  bool get _canManageItems => widget.access.can(StaffPermission.manageItems);

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEdit(Order order) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => EditOrderSheet(order: order),
    );
  }

  /// O'chirish tugmasi ikki yo'lni taklif qiladi:
  ///
  ///  * **Bekor qilish** - buyurtma bazada qoladi, sababi bilan. Mijoz
  ///    tarixida ko'rinib turadi, ya'ni keyin "nima bo'lgan edi?" degan
  ///    savolga javob bor.
  ///  * **Butunlay o'chirish** - yozuv yo'qoladi, ortga qaytarib
  ///    bo'lmaydi (masalan xato kiritilgan buyurtma).
  Future<void> _confirmDelete(Order order) async {
    // Allaqachon bekor qilingan buyurtma uchun tanlov ortiqcha - faqat
    // butunlay o'chirish qoladi.
    if (order.isCancelled) {
      await _deleteForever(order);
      return;
    }
    final choice = await showDialog<_RemoveChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${order.code} bilan nima qilamiz?'),
        content: const Text(
          'Buyurtmani bekor qilsangiz u tarixda sababi bilan saqlanadi. '
          'Butunlay o\'chirsangiz esa hech qayerda qolmaydi.',
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Yopish'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(_RemoveChoice.cancel),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: const Text('Bekor qilish'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(_RemoveChoice.delete),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Butunlay o\'chirish'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == _RemoveChoice.cancel) {
      await _cancelOrder(order);
      return;
    }
    await _deleteForever(order);
  }

  Future<void> _cancelOrder(Order order) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CancelReasonSheet(order: order),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.cancelOrder(
        order: order,
        reason: reason,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteForever(Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Butunlay o\'chirilsinmi?'),
        content: Text(
          '${order.code} (${order.customerName}) butunlay o\'chiriladi. '
          'Bu amalni ortga qaytarib bo\'lmaydi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Yo\'q'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ha, o\'chirilsin'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _service.deleteOrder(order.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _sendComment(Order order) async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sendingComment = true);
    try {
      await _service.addComment(
        orderId: order.id,
        text: text,
        authorId: widget.currentUserId,
        authorName: _byName,
      );
      _commentCtrl.clear();
    } finally {
      if (mounted) setState(() => _sendingComment = false);
    }
  }

  /// Buyurtmani qabul qilish. Topshirish sanasi shu bosqichda majburiy -
  /// hali belgilanmagan bo'lsa avval kalendar ochiladi.
  Future<void> _acceptPickup(Order order, PickupLocation? inherited) async {
    var deadline = order.deadline == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(order.deadline!);
    if (deadline == null) {
      deadline = await _pickDeadline();
      // Kalendar ochiq turganda ekran yopilgan bo'lishi mumkin.
      if (deadline == null || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      if (order.deadline == null) {
        await _service.setDeadline(
          orderId: order.id,
          deadline: deadline,
          byEmployeeId: widget.currentUserId,
          byName: _byName,
        );
      }
      // Buyurtmaning o'z manzili bo'lmasa-yu, mijozning eski
      // buyurtmasidan manzil topilgan bo'lsa - shu buyurtmaga ham
      // yozib qo'yamiz, keyin qidirish shart bo'lmaydi.
      final copy = order.hasPickupLocation ? null : inherited;
      await _service.advanceStatus(
        order: order,
        toStatus: OrderStatus.yuvishda,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
        pickupLat: copy?.latitude,
        pickupLng: copy?.longitude,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<DateTime?> _pickDeadline() async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day + 1),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Topshirish sanasini tanlang',
      cancelText: 'Bekor qilish',
      confirmText: 'Tanlash',
    );
  }

  Future<void> _saveGps(Order order) async {
    setState(() => _busy = true);
    try {
      final position = await LocationService().getCurrentLocation();
      await _service.savePickupLocation(
        orderId: order.id,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('GPS manzil saqlandi')),
        );
      }
    } on LocationFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDirections(Order order, PickupLocation? inherited) async {
    // Avval buyurtmaning o'z manzili, u bo'lmasa mijozning oldingi
    // buyurtmasidan meros qolgani ishlatiladi.
    final lat = order.pickupLat ?? inherited?.latitude;
    final lng = order.pickupLng ?? inherited?.longitude;
    if (lat == null || lng == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('GPS ma\'lumotlari saqlanmagan'),
          content: const Text(
            'Bu buyurtma olib kelinayotganda GPS manzil saqlanmagan, '
            'shu sabab xaritada yo\'nalish ko\'rsatib bo\'lmaydi. '
            'Mijozning manzili va telefon raqamidan foydalaning.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Yopish'),
            ),
          ],
        ),
      );
      return;
    }
    try {
      await LocationService().openDirections(lat, lng);
    } on LocationFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// Mijozdan pul qabul qilish - buyurtmaning istalgan bosqichida.
  ///
  /// Oldindan to'lov ham, qarzni yopish ham shu yerdan. Xizmatlar hali
  /// qo'shilmagan bo'lsa ham taxminiy summa olinaveradi.
  bool _canTakePayment(Order order) {
    if (order.isCancelled) return false;
    // Yuvish va qadoqlash bo'limlari pul qabul qilmaydi - u yerdan
    // ochilgan buyurtmada to'lov tugmasi umuman ko'rsatilmaydi.
    if (widget.section == WorkSection.yuvish ||
        widget.section == WorkSection.qadoqlash) {
      return false;
    }
    if (order.status == OrderStatus.yetgazildi) {
      // Topshirilgandan keyin bu qarzni yopish - alohida vakolat.
      return order.remainingAmount > 0 &&
          (_isAdmin || widget.access.can(StaffPermission.debtors));
    }
    return _isAdmin || _canTransport(order);
  }

  /// Qaytarib olish mumkinmi: topshirilgan xizmat bo'lishi va amal
  /// aynan Yetgazma bo'limidan bajarilishi kerak.
  bool _canReturn(Order order) {
    if (order.isCancelled) return false;
    if (!_canTransport(order)) return false;
    return order.items.any((i) => i.isDelivered);
  }

  Future<void> _takePayment(Order order) async {
    final result = await showModalBottomSheet<TakePaymentResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TakePaymentSheet(
        order: order,
        allowDiscount: widget.access.can(StaffPermission.discount),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.addPayment(
        order: order,
        amount: result.amount,
        method: result.method,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
        forgiveRemainder: result.forgiveRemainder,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deliver(Order order) async {
    final result = await showModalBottomSheet<PaymentResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PaymentDialog(
        orderTotal: order.totalPrice,
        allowDiscount: widget.access.can(StaffPermission.discount),
        alreadyPaid: order.totalReceived,
        existingDiscount: order.discountAmount,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.deliverItems(
        order: order,
        // Qolgan hamma xizmat bir yo'la topshiriladi - bir qismi
        // oldinroq berilgan bo'lsa, u qayta belgilanmaydi.
        items: order.undeliveredItems,
        paymentMethod: result.method,
        paymentAmount: result.amount,
        debtAmount: result.debtAmount,
        discountAmount: result.discountAmount,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tayyor bo'lgan xizmatlarni alohida topshirish.
  ///
  /// Qarz va skidka bu yerda so'ralmaydi: buyurtma hali tugamagan,
  /// qoldiq esa keyin olinadi.
  Future<void> _deliverPartly(Order order) async {
    final ready = order.deliverableItems;
    if (ready.isEmpty) return;
    final result = await showModalBottomSheet<TakePaymentResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PartialDeliverySheet(order: order, items: ready),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.deliverItems(
        order: order,
        items: ready,
        paymentMethod: result.method,
        paymentAmount: result.amount,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Mijoz norozi bo'lgan xizmatlarni sexga qaytarish.
  ///
  /// Faqat dastavchik (Yetgazma bo'limi) bajaradi - mijoz bilan yuzma-yuz
  /// turgan odam qaysi gilam va nima sababdan qaytayotganini biladi.
  Future<void> _returnForRewash(Order order) async {
    final request = await showModalBottomSheet<ReturnRequest>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReturnOrderSheet(order: order),
    );
    if (request == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.returnForRewash(
        order: order,
        items: request.items,
        reason: request.reason,
        byPickup: request.byPickup,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Noto'g'ri kiritilgan to'lovni o'chirish (faqat boshqaruvchi).
  Future<void> _removePayment(Order order, OrderPayment payment) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('To\'lovni o\'chirish'),
        content: Text(
          '${payment.method} orqali olingan ${fmtSom(payment.amount)} '
          'o\'chiriladi.'
          '${payment.toCashbox ? ' Summa ${payment.byName.isEmpty ? 'xodim' : payment.byName}ning qo\'lidagi puldan ham ayiriladi.' : ''}'
          '${order.status == OrderStatus.yetgazildi ? ' Qoldiq qarzga qaytadi.' : ''}',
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
    setState(() => _busy = true);
    try {
      await _service.removePayment(
        order: order,
        payment: payment,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advanceItem(Order order, OrderItem item, ItemStatus to) async {
    setState(() => _busy = true);
    try {
      await _service.updateItemStatus(
        order: order,
        item: item,
        toStatus: to,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rewash(Order order, OrderItem item) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RewashReasonDialog(productName: item.productName),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.updateItemStatus(
        order: order,
        item: item,
        toStatus: ItemStatus.qaytaYuvildi,
        rewashReason: reason,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addItemComment(Order order, OrderItem item, String text) async {
    if (text.trim().isEmpty) return;
    await _service.addItemComment(
      orderId: order.id,
      itemKey: item.key,
      text: text,
      authorId: widget.currentUserId,
      authorName: _byName,
    );
  }

  Future<void> _addProducts(Order order) async {
    final cart = await showModalBottomSheet<List<CartLine>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ProductPickerSheet(),
    );
    if (cart == null || cart.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.addItemsToOrder(
        orderId: order.id,
        items: expandCartToDrafts(cart),
        createdBy: widget.currentUserId,
        createdByName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editItem(Order order, OrderItem item) async {
    // Qo'lda kiritilgan xizmatning narxi o'zida - ro'yxatdan qidirilmaydi.
    var product = item.customProduct;
    if (product == null) {
      setState(() => _busy = true);
      try {
        product = await ProductService().getProduct(item.productId);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (!mounted) return;
    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Xizmat topilmadi, o\'lchab bo\'lmadi.')),
      );
      return;
    }
    final result = await showModalBottomSheet<ItemEditResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EditItemSheet(
        product: product!,
        currentHajm: item.hajm,
        currentPrice: item.price,
        // Xizmat turini almashtirish alohida vakolat talab qiladi.
        canChangeProduct: _canManageItems,
      ),
    );
    if (result == null || !mounted) return;
    await _service.updateItemMeasurement(
      order: order,
      item: item,
      hajm: result.hajm,
      price: result.price,
      unit: result.unit,
      quantity: result.quantity,
      newProduct: result.product,
      byEmployeeId: widget.currentUserId,
      byName: _byName,
    );
  }

  Future<void> _deleteItem(Order order, OrderItem item) async {
    // Yagona xizmat o'chirilsa buyurtma bo'sh qolardi - buning o'rniga
    // buyurtmaning o'zi bekor qilinadi.
    if (order.items.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bu buyurtmaning yagona xizmati. Uni o\'chirish '
            'o\'rniga buyurtmani bekor qiling.'),
      ));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xizmatni o\'chirish'),
        content: Text(
          '"${item.productName}" buyurtmadan butunlay o\'chiriladi va '
          'umumiy narx qayta hisoblanadi.',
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
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service.deleteItem(
        order: order,
        item: item,
        byEmployeeId: widget.currentUserId,
        byName: _byName,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Order?>(
      stream: _orderStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: Text('Buyurtma #${widget.orderId}')),
            body: StreamErrorView(error: snapshot.error!),
          );
        }
        if (!snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: Text('Buyurtma #${widget.orderId}')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final order = snapshot.data;
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: Text('Buyurtma #${widget.orderId}')),
            body: const Center(child: Text('Bu buyurtma o\'chirilgan')),
          );
        }
        return _buildBody(context, order);
      },
    );
  }

  Widget _buildBody(BuildContext context, Order order) {
    final theme = Theme.of(context);
    final dayText = dayBadgeText(order);
    final canManage = _canManage(order);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    // Har bir bo'lim faqat o'zi ishlaydigan xizmatlarni ko'radi.
    final split = splitItemsForSection(order, widget.section);

    return Scaffold(
      appBar: AppBar(
        title: Text(order.code),
        actions: [
          if (_canEditDetails(order))
            IconButton(
              tooltip: 'Tahrirlash',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openEdit(order),
            ),
          if (_canDelete)
            IconButton(
              tooltip: 'O\'chirish',
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.danger),
              onPressed: () => _confirmDelete(order),
            ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + bottomInset),
          children: [
            // Izoh eng tepada - ish boshlanishidan oldin ko'rinishi kerak.
            // Bosilsa pastdagi izohlar ro'yxati ochiladi.
            if (OrderNoteLine.hasNote(order)) ...[
              OrderNoteLine(
                order: order,
                maxLines: 4,
                onTap: () => setState(() => _commentsOpen = true),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            order.customerName,
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        StatusChip(status: order.status),
                      ],
                    ),
                    const SizedBox(height: 2),
                    PhoneLink(
                      phone: order.customerPhone,
                      style: theme.textTheme.bodyMedium,
                      iconSize: 16,
                      masked: !_canSeePhone,
                    ),
                    if (order.address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.location_on_outlined,
                              size: 16, color: context.colorTextSecondary),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Text(order.address,
                                  style: theme.textTheme.bodyMedium)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 9),
                    const Divider(height: 1),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Icon(Icons.event_rounded,
                            size: 16, color: dayBadgeColor(context, order)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.deadline == null
                                ? 'Muddat belgilanmagan'
                                : 'Topshirish: ${_dateFormat.format(DateTime.fromMillisecondsSinceEpoch(order.deadline!))}'
                                    '${dayText != null ? ' ($dayText)' : ''}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: dayBadgeColor(context, order),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Yaratdi: ${order.createdByName} · ${_timeFormat.format(DateTime.fromMillisecondsSinceEpoch(order.createdAt))}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (order.pickedUpAt != null)
                      Text(
                        'Olib kelindi: ${_timeFormat.format(DateTime.fromMillisecondsSinceEpoch(order.pickedUpAt!))}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (order.readyAt != null)
                      Text(
                        'Sex ishi tugadi: ${_timeFormat.format(DateTime.fromMillisecondsSinceEpoch(order.readyAt!))}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (order.deliveredAt != null)
                      Text(
                        // Summa bu yerda takrorlanmaydi - u pastdagi pul
                        // blokida to'liq ko'rsatiladi.
                        'Yetgazildi: ${_timeFormat.format(DateTime.fromMillisecondsSinceEpoch(order.deliveredAt!))}'
                        '${order.paymentMethod != null ? ' · ${order.paymentMethod}' : ''}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (order.isCancelled) ...[
                      const SizedBox(height: 9),
                      _CancelledNote(order: order),
                    ],
                    if (order.wasReturned) ...[
                      const SizedBox(height: 9),
                      _ReturnedNote(order: order),
                    ],
                    if (PrintReceiptButton.isAvailableFor(
                        order, widget.access)) ...[
                      const SizedBox(height: 10),
                      PrintReceiptButton(order: order, compact: false),
                    ],
                    if (OrderMoneyLine.hasSomethingToShow(order)) ...[
                      const SizedBox(height: 9),
                      const Divider(height: 1),
                      const SizedBox(height: 5),
                      OrderMoneyLine(order: order, detailed: true),
                    ],
                    // Boshqaruvchi har bir to'lovni ko'radi va noto'g'ri
                    // kiritilganini o'chira oladi.
                    if (_isAdmin && order.payments.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _PaymentsList(
                        order: order,
                        onRemove: _busy
                            ? null
                            : (payment) => _removePayment(order, payment),
                      ),
                    ],
                    if (_canTakePayment(order)) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: _compactButtonStyle,
                          onPressed: _busy ? null : () => _takePayment(order),
                          icon: const Icon(Icons.payments_rounded, size: 18),
                          label: const Text('To\'lov qilindi'),
                        ),
                      ),
                    ],
                    // Mijoz norozi bo'lsa - topshirilgan xizmatlarni
                    // sexga qaytarish. Faqat Yetgazma bo'limidan.
                    if (_canReturn(order)) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: _compactButtonStyle.copyWith(
                            foregroundColor:
                                const WidgetStatePropertyAll(AppColors.danger),
                          ),
                          onPressed:
                              _busy ? null : () => _returnForRewash(order),
                          icon: const Icon(Icons.assignment_return_rounded,
                              size: 18),
                          label: const Text('Qaytarib olish'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_driverStages(order) case final stages
                when stages.isNotEmpty) ...[
              const SizedBox(height: 12),
              _DriverCard(
                order: order,
                stages: stages,
                onChange: !_canAssignDrivers
                    ? null
                    : (stage) => _stageIsActive(order, stage)
                        ? () => _assignDriver(order, stage)
                        : null,
              ),
            ],
            if (order.status == OrderStatus.olibKelish &&
                _canTransport(order)) ...[
              const SizedBox(height: 12),
              CustomerLocationBuilder(
                phone: order.customerPhone,
                excludeOrderId: order.id,
                builder: (context, inherited) => _PickupActionCard(
                  hasGps: order.hasPickupLocation,
                  inherited: order.hasPickupLocation ? null : inherited,
                  busy: _busy,
                  onSaveGps: () => _saveGps(order),
                  onOpenDirections: () => _openDirections(order, inherited),
                  onAccept: () => _acceptPickup(order, inherited),
                ),
              ),
            ],
            // Bir qismi tayyor: qolganini kutmasdan shu qismini hozir
            // topshirish mumkin.
            if (order.isPartlyReady && _canTransport(order)) ...[
              const SizedBox(height: 12),
              CustomerLocationBuilder(
                phone: order.customerPhone,
                excludeOrderId: order.id,
                builder: (context, inherited) => SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: _compactButtonStyle,
                    onPressed: () => _openDirections(order, inherited),
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: const Text('Yo\'lga chiqish'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _TransportActionCard(
                label: '${order.deliverableItems.length} ta xizmat tayyor, '
                    'qolgani hali sexda.',
                buttonLabel: 'Tayyor qismini topshirish',
                busy: _busy,
                onPressed: () => _deliverPartly(order),
              ),
            ],
            // Tayyor yoki omborxonadagi buyurtma - ikkalasi ham
            // odatdagidek topshiriladi.
            if (order.isReadyToHandOver && _canTransport(order)) ...[
              const SizedBox(height: 12),
              CustomerLocationBuilder(
                phone: order.customerPhone,
                excludeOrderId: order.id,
                builder: (context, inherited) => SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: _compactButtonStyle,
                    onPressed: () => _openDirections(order, inherited),
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: const Text('Yo\'lga chiqish'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _TransportActionCard(
                label: order.isInWarehouse
                    ? 'Buyurtma omborxonada, topshirish kutilmoqda.'
                    : 'Barcha xizmatlar tayyor, yetgazish kutilmoqda.',
                buttonLabel: 'Yetgazildi',
                busy: _busy,
                onPressed: () => _deliver(order),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Text('Xizmatlar',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    )),
                const Spacer(),
                if (canManage)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _addProducts(order),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Xizmat qo\'shish'),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            if (order.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('Xizmat qo\'shilmagan',
                    style: theme.textTheme.bodyMedium),
              )
            else ...[
              if (split.current.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Bu bo\'limda ishlanadigan xizmat qolmadi',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              for (final item in split.current)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ItemCard(
                    key: ValueKey(item.key),
                    item: item,
                    inWorkshop: order.status.isInWorkshop,
                    canWash: _canWashHere,
                    canPackage: _canPackageHere,
                    canMeasure: _canMeasure(order),
                    canRewash: _canPackageHere &&
                        widget.access.can(StaffPermission.rewash),
                    canComment: _canComment,
                    canDelete: canManage && _canManageItems,
                    itemHistory: order.history
                        .where(
                            (h) => h.belongsToItem(item.key, item.productName))
                        .toList(),
                    onDelete: () => _deleteItem(order, item),
                    onAdvance: (to) => _advanceItem(order, item, to),
                    onRewash: () => _rewash(order, item),
                    onEdit: () => _editItem(order, item),
                    onAddComment: (text) => _addItemComment(order, item, text),
                    onPhotos: _canPhotos || item.photoCount > 0
                        ? () => _openPhotos(order, item)
                        : null,
                  ),
                ),
              // Boshqa bo'limdagi va topshirilgan xizmatlar - faqat
              // eslatma sifatida, chalkashmaslik uchun.
              if (split.hasNote) _OtherItemsNote(order: order, split: split),
            ],
            const SizedBox(height: 4),
            _DropdownSection(
              icon: Icons.mode_comment_outlined,
              label: order.comments.isEmpty
                  ? 'Izoh qoldirish'
                  : '${order.comments.length} ta izoh',
              open: _commentsOpen,
              onToggle: () => setState(() => _commentsOpen = !_commentsOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final comment in order.comments)
                    _CommentBubble(
                      authorName: comment.authorName,
                      text: comment.text,
                      createdAt: comment.createdAt,
                    ),
                  if (_canComment)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _commentCtrl,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendComment(order),
                            decoration: const InputDecoration(
                              hintText: 'Izoh yozing...',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: _sendingComment
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send_rounded, size: 20),
                          onPressed: _sendingComment
                              ? null
                              : () => _sendComment(order),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            _DropdownSection(
              icon: Icons.history_rounded,
              label: order.history.isEmpty
                  ? 'Tarix yo\'q'
                  : '${order.history.length} ta o\'zgarish tarixi',
              open: _historyOpen,
              onToggle: () => setState(() => _historyOpen = !_historyOpen),
              child: _HistoryTimeline(entries: order.history),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bo'lim amallari uchun ixcham tugma o'lchami - ekranda kamroq joy egallaydi.
final ButtonStyle _compactButtonStyle = OutlinedButton.styleFrom(
  padding: const EdgeInsets.symmetric(vertical: 10),
  minimumSize: const Size(0, 40),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

final ButtonStyle _compactFilledStyle = ElevatedButton.styleFrom(
  padding: const EdgeInsets.symmetric(vertical: 10),
  minimumSize: const Size(0, 40),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// "Olib kelish" bosqichidagi amallar.
///
/// Manzil uch holatda bo'lishi mumkin:
///  * shu buyurtmada saqlangan - darhol "Yo'lga chiqish";
///  * mijozning ESKI buyurtmasida saqlangan ([inherited]) - qaytadan
///    saqlash shart emas, baribir "Yo'lga chiqish";
///  * umuman yo'q - "GPS manzilni saqlash".
/// O'chirish tugmasi bosilganda tanlanadigan yo'l.
enum _RemoveChoice { cancel, delete }

/// Buyurtma bo'yicha olingan barcha to'lovlar - kim, qachon, qanday usulda.
/// Boshqaruvchi noto'g'ri kiritilganini o'chira oladi.
class _PaymentsList extends StatelessWidget {
  const _PaymentsList({required this.order, required this.onRemove});

  final Order order;
  final ValueChanged<OrderPayment>? onRemove;

  static final _time = DateFormat('dd.MM.yyyy HH:mm');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('To\'lovlar', style: theme.textTheme.bodySmall),
          for (final p in order.payments)
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${fmtSom(p.amount)} · ${p.method}',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          [
                            p.kind.label,
                            if (p.byName.isNotEmpty) p.byName,
                            if (p.at > 0)
                              _time.format(
                                  DateTime.fromMillisecondsSinceEpoch(p.at)),
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'To\'lovni o\'chirish',
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove == null ? null : () => onRemove!(p),
                  icon: const Icon(Icons.delete_outline_rounded,
                      size: 20, color: AppColors.danger),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Qaytarilgan buyurtma haqidagi izoh - sababi va nechinchi marta.
class _ReturnedNote extends StatelessWidget {
  const _ReturnedNote({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = order.returnedAt;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_return_rounded,
                  size: 17, color: AppColors.danger),
              const SizedBox(width: 7),
              Text(
                order.returnCount > 1
                    ? 'Qaytarilgan (${order.returnCount} marta)'
                    : 'Qaytarilgan',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (order.returnReason != null && order.returnReason!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text('Sabab: ${order.returnReason}',
                style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 3),
          Text(
            [
              if (order.returnedByName != null &&
                  order.returnedByName!.isNotEmpty)
                order.returnedByName!,
              if (at != null)
                _timeFormat.format(DateTime.fromMillisecondsSinceEpoch(at)),
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Mijoz qayta to\'lamaydi - olingan pul o\'z joyida qoladi.',
            style: theme.textTheme.bodySmall
                ?.copyWith(fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}

/// Bekor qilingan buyurtma haqidagi izoh - sababi bilan.
class _CancelledNote extends StatelessWidget {
  const _CancelledNote({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = order.cancelledAt;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.block_rounded,
                  size: 17, color: AppColors.danger),
              const SizedBox(width: 7),
              Text(
                'Bekor qilingan',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (order.cancelReason != null) ...[
            const SizedBox(height: 5),
            Text('Sabab: ${order.cancelReason}',
                style: theme.textTheme.bodyMedium),
          ],
          if (at != null || order.cancelledByName != null) ...[
            const SizedBox(height: 3),
            Text(
              [
                if (order.cancelledByName != null) order.cancelledByName!,
                if (at != null)
                  _timeFormat.format(DateTime.fromMillisecondsSinceEpoch(at)),
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Bekor qilish sababi - majburiy, bo'sh qoldirib bo'lmaydi.
class _CancelReasonSheet extends StatefulWidget {
  const _CancelReasonSheet({required this.order});

  final Order order;

  @override
  State<_CancelReasonSheet> createState() => _CancelReasonSheetState();
}

class _CancelReasonSheetState extends State<_CancelReasonSheet> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Sababni yozing');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Buyurtmani bekor qilish',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.order.code} · ${widget.order.customerName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'Bekor qilish sababi',
                hintText: 'masalan: mijoz olib ketdi',
                errorText: _error,
                prefixIcon: const Icon(Icons.edit_note_rounded),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
              onPressed: _submit,
              icon: const Icon(Icons.block_rounded, size: 18),
              label: const Text('Bekor qilish'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupActionCard extends StatelessWidget {
  const _PickupActionCard({
    required this.hasGps,
    required this.inherited,
    required this.busy,
    required this.onSaveGps,
    required this.onOpenDirections,
    required this.onAccept,
  });

  final bool hasGps;
  final PickupLocation? inherited;
  final bool busy;
  final VoidCallback onSaveGps;
  final VoidCallback onOpenDirections;
  final VoidCallback onAccept;

  bool get _hasAnyLocation => hasGps || inherited != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final from = inherited;

    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.primary.withValues(alpha: 0.06),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasAnyLocation) ...[
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: AppColors.success, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      from == null
                          ? 'Manzil GPS orqali saqlangan'
                          : 'Manzil oldingi buyurtmadan olindi (#${from.orderId})',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: _compactButtonStyle,
                onPressed: onOpenDirections,
                icon: const Icon(Icons.directions_rounded, size: 18),
                label: const Text('Yo\'lga chiqish'),
              ),
              // Mijoz ko'chib o'tgan bo'lsa manzilni yangilash kerak -
              // imkoniyat qoladi, lekin ikkinchi darajada.
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: busy ? null : onSaveGps,
                  icon: const Icon(Icons.my_location_rounded, size: 16),
                  label: const Text('Manzil o\'zgargan - yangilash'),
                ),
              ),
            ] else ...[
              OutlinedButton.icon(
                style: _compactButtonStyle,
                onPressed: busy ? null : onSaveGps,
                icon: const Icon(Icons.location_on_rounded, size: 18),
                label: const Text('GPS manzilni saqlash'),
              ),
              const SizedBox(height: 8),
            ],
            ElevatedButton(
              style: _compactFilledStyle,
              onPressed: busy ? null : onAccept,
              child: const Text('Qabul qilindi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransportActionCard extends StatelessWidget {
  const _TransportActionCard({
    required this.label,
    required this.buttonLabel,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final String buttonLabel;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.primary.withValues(alpha: 0.06),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            ElevatedButton(
              style: _compactFilledStyle,
              onPressed: busy ? null : onPressed,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _DropdownSection extends StatelessWidget {
  const _DropdownSection({
    required this.icon,
    required this.label,
    required this.open,
    required this.onToggle,
    required this.child,
  });

  final IconData icon;
  final String label;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Icon(icon, size: 18, color: context.colorTextSecondary),
                const SizedBox(width: 8),
                Text(label, style: theme.textTheme.bodyMedium),
                const SizedBox(width: 4),
                Icon(
                  open
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: context.colorTextSecondary,
                ),
              ],
            ),
          ),
        ),
        if (open)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: child),
      ],
    );
  }
}

/// "O'zgarishlar tarixi" - har bir yozuv tartib raqami, rangli ikonka va
/// inson tilidagi tavsif bilan, vertikal chiziq orqali ulangan holda.
class _HistoryTimeline extends StatelessWidget {
  const _HistoryTimeline({required this.entries});

  final List<OrderHistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Text('Hali hech qanday o\'zgarish yo\'q',
          style: Theme.of(context).textTheme.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++)
          _HistoryRow(
            index: i + 1,
            isLast: i == entries.length - 1,
            entry: entries[i],
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.index,
    required this.isLast,
    required this.entry,
  });

  final int index;
  final bool isLast;
  final OrderHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = _historyVisual(entry);
    final time =
        _timeFormat.format(DateTime.fromMillisecondsSinceEpoch(entry.at));

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: visual.color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(visual.icon, size: 13, color: visual.color),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    color: context.colorBorder,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$index. ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: context.colorTextSecondary,
                          ),
                        ),
                        TextSpan(
                          text: visual.text,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$time · ${entry.byName}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: context.colorTextSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentBubble extends StatelessWidget {
  const _CommentBubble({
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  final String authorName;
  final String text;
  final int createdAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                authorName,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: context.colorTextPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                createdAt == 0
                    ? ''
                    : _timeFormat
                        .format(DateTime.fromMillisecondsSinceEpoch(createdAt)),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: context.colorTextSecondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(text, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Boshqa bo'limda turgan va allaqachon topshirilgan xizmatlar eslatmasi.
///
/// Ro'yxatning o'zi bo'lim bo'yicha filtrlangani uchun, xodim "qolgan
/// mahsulotlar qayerda?" degan savolga javobni shu yerdan oladi. Bosilsa
/// ularning ro'yxati ochiladi - faqat ko'rish uchun.
class _OtherItemsNote extends StatefulWidget {
  const _OtherItemsNote({required this.order, required this.split});

  final Order order;
  final SectionItems split;

  @override
  State<_OtherItemsNote> createState() => _OtherItemsNoteState();
}

class _OtherItemsNoteState extends State<_OtherItemsNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Shu bo'limda ko'rsatilmagan barcha xizmatlar.
    final shown = widget.split.current.map((i) => i.key).toSet();
    final others =
        widget.order.items.where((i) => !shown.contains(i.key)).toList();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colorBorder),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Icon(Icons.swap_horiz_rounded,
                      size: 17, color: context.colorTextSecondary),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.split.noteLabel,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(Icons.expand_more_rounded,
                        size: 19, color: context.colorTextSecondary),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                children: [
                  for (final item in others)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.itemId.isEmpty
                                  ? item.productName
                                  : '${item.itemId}  ${item.productName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            itemStatusLabel(item),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: itemStatusColor(context, item),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Bitta xizmat (mahsulot birligi) kartasi. Tugmalar faqat tegishli
/// bo'lim vakolati bo'lganda va aynan o'sha bo'limdan ochilganda
/// ko'rsatiladi - aks holda karta faqat ko'rish uchun chiziladi.
class _ItemCard extends StatefulWidget {
  const _ItemCard({
    super.key,
    required this.item,
    required this.inWorkshop,
    required this.canWash,
    required this.canPackage,
    required this.canMeasure,
    required this.canRewash,
    required this.canComment,
    required this.canDelete,
    required this.itemHistory,
    required this.onAdvance,
    required this.onRewash,
    required this.onEdit,
    required this.onDelete,
    required this.onAddComment,
    this.onPhotos,
  });

  final OrderItem item;

  /// Rasmlar oynasi. null - tugma ko'rsatilmaydi (vakolat ham, rasm ham
  /// yo'q).
  final VoidCallback? onPhotos;

  /// Shu xizmatga tegishli tarix yozuvlari (vaqt bo'yicha tartiblangan).
  final List<OrderHistoryEntry> itemHistory;

  /// Izoh yozish vakolati. Yo'q bo'lsa izohlar faqat o'qiladi.
  final bool canComment;

  /// Buyurtma sexga tushganmi. "Olib kelish" bosqichida hajm kiritish
  /// hali majburiy emas.
  final bool inWorkshop;

  /// Yuvish bo'limidan turib ishlash vakolati (qadoqlashga o'tkazish).
  final bool canWash;

  /// Qadoqlash bo'limidan turib ishlash vakolati (qadoqlandi / qayta yuvish).
  final bool canPackage;

  /// O'lchash va tahrirlash vakolati (bo'lim + "O'lchash va narx" huquqi).
  final bool canMeasure;

  /// Qayta yuvishga qaytarish vakolati (Qadoqlash bo'limi + alohida huquq).
  final bool canRewash;

  /// Xizmatni buyurtmadan o'chirish vakolati.
  final bool canDelete;

  final ValueChanged<ItemStatus> onAdvance;
  final VoidCallback onRewash;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Navbatda turgan xizmatda yuvishni boshlash.

  final Future<void> Function(String text) onAddComment;

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  Future<void> _openComments() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemCommentsSheet(
        title: widget.item.productName,
        comments: widget.item.comments,
        canWrite: widget.canComment,
        onSend: widget.onAddComment,
      ),
    );
  }

  Future<void> _openHistory() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemHistorySheet(
        title: widget.item.productName,
        entries: widget.itemHistory,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final color = itemStatusColor(context, item);
    final unmeasured = item.hajm.isEmpty;
    // Hajm faqat buyurtma Yuvish bo'limiga o'tgach majburiy bo'ladi.
    final mustMeasureNow = widget.inWorkshop && unmeasured;
    // "Tayyor" holatidagi xizmat qulflanadi - hajmi ham, ma'lumoti ham
    // boshqa hech qachon o'zgartirilmaydi.
    final locked = item.status == ItemStatus.tayyor;
    final showEdit = widget.canMeasure && !locked;
    final showRewash =
        widget.canRewash && item.status == ItemStatus.qadoqlashda;

    return Container(
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: mustMeasureNow
              ? AppColors.danger.withValues(alpha: 0.45)
              : context.colorBorder,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(11, 6, 6, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (item.itemId.isNotEmpty)
                        TextSpan(
                          text: '${item.itemId}  ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.colorTextSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      TextSpan(
                        text: item.productName,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _ItemIconButton(
                icon: Icons.history_rounded,
                tooltip: 'O\'zgarishlar tarixi',
                onTap: _openHistory,
              ),
              _ItemIconButton(
                icon: Icons.mode_comment_outlined,
                tooltip: 'Izohlar',
                badge: item.comments.length,
                onTap: _openComments,
              ),
              if (widget.onPhotos != null)
                _ItemIconButton(
                  icon: item.photoCount > 0
                      ? Icons.photo_library_rounded
                      : Icons.add_a_photo_outlined,
                  tooltip: 'Rasmlar (oldin / keyin)',
                  color: item.photoCount > 0 ? AppColors.primary : null,
                  badge: item.photoCount,
                  onTap: widget.onPhotos!,
                ),
              if (showRewash)
                _ItemIconButton(
                  icon: Icons.replay_rounded,
                  tooltip: 'Qayta yuvishga qaytarish',
                  color: AppColors.danger,
                  onTap: widget.onRewash,
                ),
              // O'lchanmagan xizmat - yonib o'chuvchi undov. Alohida
              // "O'lchash" tugmasi kerak emas: qalamchaning o'zi shu ishni
              // bajaradi, undov esa diqqatni tortadi.
              if (mustMeasureNow) const _BlinkingWarning(),
              if (showEdit)
                _ItemIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'O\'lchash va tahrirlash',
                  onTap: widget.onEdit,
                ),
              if (widget.canDelete && !locked)
                _ItemIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Xizmatni o\'chirish',
                  color: AppColors.danger,
                  onTap: widget.onDelete,
                ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  itemStatusLabel(item),
                  style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5),
                ),
              ),
              const Spacer(),
              if (!unmeasured)
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Text(
                    '${item.hajm}  ·  ${fmtSom(item.price)}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          if (item.rewashReason != null && item.rewashReason!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              'Qayta yuvish sababi: ${item.rewashReason}',
              style:
                  theme.textTheme.bodySmall?.copyWith(color: AppColors.danger),
            ),
          ],
          ..._buildActions(context, item, mustMeasureNow),
        ],
      ),
    );
  }

  /// Holatni o'zgartiruvchi tugmalar. Vakolat bo'lmasa umuman
  /// qaytarilmaydi - ortiqcha eslatma matni ham chiqarilmaydi.
  List<Widget> _buildActions(
      BuildContext context, OrderItem item, bool mustMeasureNow) {
    // Topshirilgan xizmat ustida boshqa ish qilinmaydi.
    if (item.isDelivered) return const [];

    if (item.status.isWashing && widget.canWash) {
      // O'lchanmagan xizmat keyingi bosqichga o'tmaydi - tugma shunchaki
      // ko'rsatilmaydi (eslatma matni chiqarilmaydi, undov belgisining
      // o'zi yetarli).
      if (mustMeasureNow) return const [];

      // "Yuvildi" - xizmat qadoqlashga o'tadi va yuvish ishi AYNAN shu
      // tugmani bosgan xodimga yoziladi (o'lchagan yoki qo'shgan
      // odamga emas).
      return [
        const SizedBox(height: 7),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: _compactItemButtonStyle,
            onPressed: () => widget.onAdvance(ItemStatus.qadoqlashda),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Yuvildi'),
          ),
        ),
        const SizedBox(height: 4),
      ];
    }

    if (item.status == ItemStatus.qadoqlashda && widget.canPackage) {
      return [
        const SizedBox(height: 7),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: _compactItemButtonStyle,
            onPressed: () => widget.onAdvance(ItemStatus.tayyor),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Qadoqlandi'),
          ),
        ),
        const SizedBox(height: 4),
      ];
    }

    return const [];
  }
}

final ButtonStyle _compactItemButtonStyle = ElevatedButton.styleFrom(
  padding: const EdgeInsets.symmetric(vertical: 8),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// Xizmat kartasidagi ixcham ikonka tugmasi. Ixtiyoriy [badge] soni
/// ikonkaning yuqori o'ng burchagida kichik raqam sifatida chiqadi.
class _ItemIconButton extends StatelessWidget {
  const _ItemIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
    this.badge = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: badge > 0
          ? Badge(
              label: Text('$badge'),
              textStyle: const TextStyle(fontSize: 9),
              child: Icon(icon,
                  size: 17, color: color ?? context.colorTextSecondary),
            )
          : Icon(icon, size: 17, color: color ?? context.colorTextSecondary),
      onPressed: onTap,
    );
  }
}

/// O'lchanmagan xizmat uchun yonib o'chuvchi undov belgisi - diqqatni
/// tortadi, lekin ekranga qo'shimcha matn qo'shmaydi.
class _BlinkingWarning extends StatefulWidget {
  const _BlinkingWarning();

  @override
  State<_BlinkingWarning> createState() => _BlinkingWarningState();
}

class _BlinkingWarningState extends State<_BlinkingWarning>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  late final Animation<double> _opacity =
      Tween<double>(begin: 1, end: 0.15).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Hajmi kiritilmagan',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FadeTransition(
          opacity: _opacity,
          child: const Icon(Icons.error_rounded,
              size: 19, color: AppColors.danger),
        ),
      ),
    );
  }
}

/// Bitta xizmatning izohlari - alohida oynada ochiladi. Vakolat bo'lmasa
/// izohlar faqat o'qiladi (yozish maydoni ko'rsatilmaydi).
class _ItemCommentsSheet extends StatefulWidget {
  const _ItemCommentsSheet({
    required this.title,
    required this.comments,
    required this.canWrite,
    required this.onSend,
  });

  final String title;
  final List<Comment> comments;
  final bool canWrite;
  final Future<void> Function(String text) onSend;

  @override
  State<_ItemCommentsSheet> createState() => _ItemCommentsSheetState();
}

class _ItemCommentsSheetState extends State<_ItemCommentsSheet> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  /// Yuborilgan izohlar oyna yopilmasdan darhol ko'rinishi uchun -
  /// jonli oqim ortdagi ekranni yangilaydi, lekin bu oyna emas.
  late final List<Comment> _local = [...widget.comments];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(text);
      if (!mounted) return;
      setState(() {
        _local.add(Comment(
          key: 'local-${DateTime.now().microsecondsSinceEpoch}',
          text: text,
          authorId: '',
          authorName: 'Siz',
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
        _ctrl.clear();
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: widget.title,
      subtitle: 'Izohlar',
      icon: Icons.mode_comment_outlined,
      children: [
        if (_local.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: Text('Hali izoh yo\'q',
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          )
        else
          for (final c in _local)
            _CommentBubble(
              authorName: c.authorName,
              text: c.text,
              createdAt: c.createdAt,
            ),
        if (widget.canWrite) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Izoh yozing...',
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                icon: _sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded, size: 20),
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Bitta xizmatning o'zgarishlar tarixi - alohida oynada.
class _ItemHistorySheet extends StatelessWidget {
  const _ItemHistorySheet({required this.title, required this.entries});

  final String title;
  final List<OrderHistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    return _SheetScaffold(
      title: title,
      subtitle: 'O\'zgarishlar tarixi',
      icon: Icons.history_rounded,
      children: [
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: Text('Bu xizmat bo\'yicha o\'zgarish yo\'q',
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          )
        else
          _HistoryTimeline(entries: entries),
      ],
    );
  }
}

/// Xizmat oynalari uchun umumiy qobiq - sarlavha, tutqich va joy.
class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.children,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: context.colorBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: theme.textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis),
                      Text(subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O'lchash oynasidan qaytadigan natija - xizmat turi ham almashtirilgan
/// bo'lishi mumkin, shu sabab mahsulot ma'lumoti ham qaytariladi.
class ItemEditResult {
  const ItemEditResult({
    required this.product,
    required this.hajm,
    required this.price,
    required this.unit,
    required this.quantity,
  });

  final Product product;
  final String hajm;
  final double price;
  final MeasureUnit unit;
  final double quantity;
}

class _EditItemSheet extends StatefulWidget {
  const _EditItemSheet({
    required this.product,
    required this.currentHajm,
    required this.currentPrice,
    required this.canChangeProduct,
  });

  final Product product;
  final String currentHajm;
  final double currentPrice;

  /// Xizmat turini almashtirish vakolati ("Xizmatlarni boshqarish").
  final bool canChangeProduct;

  @override
  State<_EditItemSheet> createState() => _EditItemSheetState();
}

class _EditItemSheetState extends State<_EditItemSheet> {
  late Product _product = widget.product;
  late ItemMeasurement _measurement = ItemMeasurement(_product);

  @override
  void dispose() {
    _measurement.dispose();
    super.dispose();
  }

  /// Boshqa xizmat turi tanlanganda o'lchash maydonlari ham o'zgaradi
  /// (masalan m² dan kg ga), shu sabab holat noldan qayta quriladi.
  Future<void> _changeProduct() async {
    final picked = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ProductPickerSheet(singleSelection: true),
    );
    if (picked == null || !mounted || picked.id == _product.id) return;
    setState(() {
      _measurement.dispose();
      _product = picked;
      _measurement = ItemMeasurement(picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changed = _product.id != widget.product.id;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_product.name} — o\'lchash',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (widget.canChangeProduct)
                  IconButton(
                    tooltip: 'Xizmat turini almashtirish',
                    icon: const Icon(Icons.swap_horiz_rounded),
                    onPressed: _changeProduct,
                  ),
              ],
            ),
            if (changed)
              Text(
                'Xizmat turi almashtirildi: ${widget.product.name} → ${_product.name}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.warning),
              )
            else if (widget.currentHajm.isNotEmpty)
              Text(
                'Joriy: ${widget.currentHajm} · ${fmtSom(widget.currentPrice)}',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            ItemMeasurementForm(
              // Tur almashganda forma to'liq qayta qurilishi uchun.
              key: ValueKey(_product.id),
              item: _measurement,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _measurement.isValid
                  ? () => Navigator.of(context).pop(ItemEditResult(
                        product: _product,
                        hajm: _measurement.hajm,
                        price: _measurement.price,
                        unit: _measurement.unit,
                        quantity: _measurement.quantity,
                      ))
                  : null,
              child: const Text('Saqlash'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Qayta yuvishga qaytarish tasdig'i - sabab kiritilmasa tasdiqlab
/// bo'lmaydi, chunki sabab tarixga yoziladi.
class _RewashReasonDialog extends StatefulWidget {
  const _RewashReasonDialog({required this.productName});

  final String productName;

  @override
  State<_RewashReasonDialog> createState() => _RewashReasonDialogState();
}

class _RewashReasonDialogState extends State<_RewashReasonDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Qayta yuvishga qaytarilsinmi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '"${widget.productName}" qadoqlashdan yuvishga qaytariladi.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Sababi',
              hintText: 'Sababni yozing...',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Bekor qilish'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: _ctrl.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: const Text('Qaytarish'),
        ),
      ],
    );
  }
}
