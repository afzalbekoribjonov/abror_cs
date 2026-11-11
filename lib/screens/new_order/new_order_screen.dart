import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/calculation_method.dart';
import '../../models/employee.dart';
import '../../models/order.dart';
import '../../models/order_status.dart';
import '../../models/staff_access.dart';
import '../../models/work_section.dart';
import '../../services/employee_service.dart';
import '../../services/order_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/customer_history.dart';
import '../../utils/driver_assignment.dart';
import '../../utils/driver_suggestion.dart';
import '../../utils/number_format.dart';
import '../../utils/phone.dart';
import '../../widgets/customer_lookup_action.dart';
import '../../widgets/employee_app_bar_title.dart';
import '../../widgets/required_label.dart';
import '../../widgets/section_menu_action.dart';
import '../dispatch/driver_picker.dart';
import 'cart_line.dart';
import 'product_picker_sheet.dart';

final _deadlineFormat = DateFormat('dd.MM.yyyy');

class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.access,
  });

  final String currentUserId;
  final String currentUserName;
  final StaffAccess access;

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  DeliveryType _deliveryType = DeliveryType.olibKelish;
  DateTime? _deadline;
  final List<CartLine> _cart = [];
  String? _error;
  bool _creating = false;

  // ---- Tanish mijozni topib, ma'lumotini o'zi to'ldirish --------------
  StreamSubscription<List<Order>>? _lookupSub;
  String? _lookupPhone;
  CustomerHistory? _known;
  PickupLocation? _knownLocation;

  /// Mijozning topilgan buyurtmalari - dastavchi tavsiyasi uchun.
  List<Order> _customerOrders = const [];

  // ---- Olib keluvchini shu yerning o'zida tanlash ----------------------
  StreamSubscription<List<Employee>>? _employeesSub;
  StreamSubscription<List<Order>>? _activeSub;
  List<Employee> _drivers = const [];
  List<Order> _active = const [];
  DriverChoice? _driver;

  /// Shu raqam uchun to'ldirish bir marta bajariladi - xodim ataylab
  /// o'chirgan maydonni oqim har yangilanganda qayta to'ldirmasligi kerak.
  bool _autofillDone = false;
  bool _autofilled = false;

  bool get _canCreate => widget.access.has(WorkSection.yangi);

  /// Dastavchi biriktirish - boshqaruvchi va Nazorat xodimi.
  bool get _canAssign =>
      widget.access.isAdmin || widget.access.has(WorkSection.nazorat);

  @override
  void initState() {
    super.initState();
    _phoneCtrl.addListener(_onPhoneChanged);
    if (_canCreate && _canAssign) {
      _employeesSub = EmployeeService().streamEmployees().listen(
            (e) => setState(() => _drivers = driversOf(e)),
            onError: (Object _) {},
          );
      // Kundalik oqim allaqachon ochiq - qo'shimcha trafik yo'q.
      _activeSub = OrderService().streamActiveOrders().listen(
            (o) => setState(() => _active = o),
            onError: (Object _) {},
          );
    }
  }

  @override
  void dispose() {
    _lookupSub?.cancel();
    _employeesSub?.cancel();
    _activeSub?.cancel();
    _phoneCtrl.removeListener(_onPhoneChanged);
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  /// Raqam to'liq kiritilgach, o'sha mijozning buyurtmalari so'raladi.
  ///
  /// So'rov `customerPhone` indeksi bo'yicha aniq ketadi va AppBar'dagi
  /// mijoz tarixi tugmasi bilan bitta oqimni bo'lishadi - ya'ni
  /// qo'shimcha trafik yo'q.
  void _onPhoneChanged() {
    final text = _phoneCtrl.text;
    final phone = isCompletePhone(text) ? normalizePhone(text) : null;
    if (phone == _lookupPhone) return;

    _lookupPhone = phone;
    _lookupSub?.cancel();
    _lookupSub = null;
    setState(() {
      _known = null;
      _knownLocation = null;
      _customerOrders = const [];
      _autofillDone = false;
      _autofilled = false;
    });
    if (phone == null) return;

    _lookupSub = OrderService().streamOrdersByPhone(phone).listen(
      (orders) {
        if (!mounted || phone != _lookupPhone) return;
        final history = customerHistoryFor(orders, phone);
        if (history.isEmpty) return;
        setState(() {
          _customerOrders = orders;
          _known = history;
          _knownLocation = lastPickupLocationFor(orders, phone);
          if (!_autofillDone) {
            _autofillDone = true;
            _autofilled = _fillFromHistory(history);
          }
        });
      },
      // Topilmasa forma o'zgarmaydi - yangi mijoz odatdagidek kiritiladi.
      onError: (Object _) {},
    );
  }

  /// Faqat BO'SH maydonlar to'ldiriladi - xodim qo'lda yozganini hech
  /// qachon almashtirmaydi.
  bool _fillFromHistory(CustomerHistory history) {
    var filled = false;
    if (_nameCtrl.text.trim().isEmpty && history.name.isNotEmpty) {
      _nameCtrl.text = history.name;
      filled = true;
    }
    if (_addressCtrl.text.trim().isEmpty && history.address.isNotEmpty) {
      _addressCtrl.text = history.address;
      filled = true;
    }
    return filled;
  }

  Future<void> _addProducts() async {
    final result = await showModalBottomSheet<List<CartLine>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ProductPickerSheet(),
    );
    if (result == null || result.isEmpty || !mounted) return;
    setState(() => _cart.addAll(result));
  }

  void _removeLine(int index) {
    setState(() => _cart.removeAt(index));
  }

  /// Tavsiya: shu mijozga yo'l-yo'lakay boradigan yoki oldin borgan
  /// dastavchi (qarang: [suggestDriver]).
  DriverSuggestion? get _suggestion {
    final location = _knownLocation;
    return suggestDriver(
      driverIds: [for (final d in _drivers) d.id],
      stage: DriverStage.pickup,
      activeOrders: _active,
      customerPhone: _lookupPhone ?? '',
      location: location == null
          ? null
          : (lat: location.latitude, lng: location.longitude),
      customerHistory: _customerOrders,
    );
  }

  Future<void> _pickDriver(DriverSuggestion? suggestion) async {
    final choice = await showDriverPicker(
      context,
      drivers: _drivers,
      orders: _active,
      stage: DriverStage.pickup,
      count: 1,
      currentDriverId: _driver?.id ?? '',
      suggestion: suggestion,
    );
    if (choice == null || !mounted) return;
    setState(() => _driver = choice.isNone ? null : choice);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    // Ko'pincha ertangi kunga topshiriladi - shu sabab kalendar ochilganda
    // standart sifatida ertangi kun tanlangan holda ochiladi, bitta bosish
    // bilan tasdiqlash mumkin.
    final defaultDay = DateTime(now.year, now.month, now.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? defaultDay,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Topshirish sanasini tanlang',
      cancelText: 'Bekor qilish',
      confirmText: 'Tanlash',
    );
    if (picked != null && mounted) setState(() => _deadline = picked);
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || !isCompletePhone(_phoneCtrl.text)) {
      setState(
          () => _error = 'Ism-familiya va to\'liq telefon raqamini kiriting');
      return;
    }
    setState(() {
      _error = null;
      _creating = true;
    });
    try {
      final orderId = await OrderService().createOrder(
        customerName: _nameCtrl.text,
        customerPhone: _phoneCtrl.text,
        address: _addressCtrl.text,
        deadline: _deadline,
        deliveryType: _deliveryType,
        items: expandCartToDrafts(_cart),
        createdBy: widget.currentUserId,
        createdByName: widget.currentUserName,
        comment: _commentCtrl.text,
        pickupLat: _knownLocation?.latitude,
        pickupLng: _knownLocation?.longitude,
        pickupDriverId: _driver?.id ?? '',
        pickupDriverName: _driver?.name ?? '',
      );
      if (!mounted) return;
      // Ro'yxatga qaytamiz - yangi buyurtma darhol tepada ko'rinadi.
      // Xabarni ochgan ekran ko'rsatadi.
      Navigator.of(context).pop(orderId);
      return;
    } on TimeoutException {
      // Buyurtma raqami serverdagi hisoblagichdan olinadi - internetsiz
      // yangi buyurtma ochib bo'lmaydi (boshqa amallar esa ishlayveradi).
      setState(() => _error =
          'Internet aloqasi yo\'q. Yangi buyurtma yaratish uchun aloqa '
              'kerak - qolgan ishlar aloqasiz ham davom etadi.');
    } catch (_) {
      setState(() => _error = 'Buyurtmani saqlab bo\'lmadi. Qayta urining.');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: EmployeeAppBarTitle(
          title: 'Yangi buyurtma',
          employeeName: widget.currentUserName,
          access: widget.access,
        ),
        actions: [
          // Raqam to'liq kiritilib, o'sha mijozning buyurtmasi topilsa -
          // shu yerda belgi paydo bo'ladi. Aks holda ko'rinmaydi.
          CustomerLookupAction(
            phoneListenable: _phoneCtrl,
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
          AdminPanelAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
          SectionMenuAction(
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            access: widget.access,
          ),
        ],
      ),
      body: !_canCreate
          ? _buildNoAccess(context)
          : SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
                child: _buildForm(context, theme),
              ),
            ),
    );
  }

  /// Vakolat berilmagan xodim uchun - hech qanday forma ko'rsatilmaydi.
  Widget _buildNoAccess(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded,
                size: 40, color: context.colorTextSecondary),
            const SizedBox(height: 12),
            Text(
              'Buyurtma yaratish vakolati berilmagan',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  /// "Olib keluvchi" maydoni va tanlanmagan bo'lsa - bir bosishda
  /// tanlanadigan tavsiya.
  Widget _buildDriverField(ThemeData theme) {
    final suggestion = _driver == null ? _suggestion : null;
    final suggested = [
      for (final d in _drivers)
        if (d.id == suggestion?.driverId) d,
    ].firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => _pickDriver(_suggestion),
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: DriverStage.pickup.role,
              prefixIcon: const Icon(Icons.assignment_ind_rounded),
              suffixIcon: _driver == null
                  ? const Icon(Icons.expand_more_rounded)
                  : IconButton(
                      tooltip: 'Tozalash',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _driver = null),
                    ),
            ),
            child: Text(
              _driver?.name ?? 'Biriktirilmagan',
              style: _driver == null
                  ? TextStyle(color: theme.textTheme.bodySmall?.color)
                  : null,
            ),
          ),
        ),
        if (suggestion != null && suggested != null) ...[
          const SizedBox(height: 8),
          _SuggestionNote(
            name: suggested.fullName,
            reason: suggestion.label,
            onSelect: () => setState(
                () => _driver = DriverChoice(suggested.id, suggested.fullName)),
          ),
        ],
      ],
    );
  }

  Widget _buildForm(BuildContext context, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Telefon raqami BIRINCHI turadi: u to'liq kiritilishi bilan
        // tanish mijoz qidiriladi va ism, manzil, GPS o'zi to'ladi.
        // Shu sabab uni ismdan oldin so'rash qolgan ishni tejaydi.
        TextField(
          controller: _phoneCtrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
          ],
          decoration: InputDecoration(
            label: requiredLabel('Telefon raqami'),
            hintText: '+998 90 123 45 67',
          ),
        ),
        if (_known != null) ...[
          const SizedBox(height: 8),
          _KnownCustomerNote(
            history: _known!,
            hasLocation: _knownLocation != null,
            autofilled: _autofilled,
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _nameCtrl,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(label: requiredLabel('Ism familiya')),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _addressCtrl,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Manzil',
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: _pickDeadline,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Topshirish sanasi',
              suffixIcon: _deadline == null
                  ? const Icon(Icons.calendar_month_rounded)
                  : IconButton(
                      tooltip: 'Tozalash',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _deadline = null),
                    ),
            ),
            child: Text(
              _deadline == null
                  ? 'Sanani tanlang'
                  : _deadlineFormat.format(_deadline!),
              style: _deadline == null
                  ? TextStyle(color: theme.textTheme.bodySmall?.color)
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 18),
        _DeliveryToggle(
          value: _deliveryType,
          onChanged: (v) => setState(() => _deliveryType = v),
        ),
        if (_canAssign && _deliveryType == DeliveryType.olibKelish) ...[
          const SizedBox(height: 14),
          _buildDriverField(theme),
        ],
        const SizedBox(height: 18),
        TextField(
          controller: _commentCtrl,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Izoh',
          ),
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            Text('Xizmatlar', style: theme.textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: _addProducts,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Xizmat qo\'shish'),
            ),
          ],
        ),
        if (_cart.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'Hali xizmat qo\'shilmagan',
              style: theme.textTheme.bodySmall,
            ),
          )
        else
          ...List.generate(_cart.length, (i) {
            final line = _cart[i];
            return Card(
              margin: const EdgeInsets.only(top: 8),
              child: ListTile(
                dense: true,
                title: Text(line.product.name),
                subtitle: Text(line.product.method == CalculationMethod.dona
                    ? 'Soni: ${line.quantity}'
                    : 'Soni: ${line.quantity} · hajmi keyinroq kiritiladi'),
                trailing: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => _removeLine(i),
                ),
              ),
            );
          }),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _creating ? null : _submit,
          child: _creating
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: Colors.white),
                )
              : const Text('Buyurtma yaratish'),
        ),
      ],
    );
  }
}

/// Tavsiya qilingan dastavchi - "Tanlash" bilan bir bosishda biriktiriladi.
class _SuggestionNote extends StatelessWidget {
  const _SuggestionNote({
    required this.name,
    required this.reason,
    required this.onSelect,
  });

  final String name;
  final String reason;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 6, 4, 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded,
              size: 17, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tavsiya: $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(reason, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: onSelect, child: const Text('Tanlash')),
        ],
      ),
    );
  }
}

/// Raqam bo'yicha tanish mijoz topilganda chiqadigan qator.
///
/// Xodim nima o'zgarganini aniq ko'rishi kerak: qaysi ma'lumot o'zi
/// to'ldirildi, manzil nuqtasi bormi va mijozning qarzi bormi.
class _KnownCustomerNote extends StatelessWidget {
  const _KnownCustomerNote({
    required this.history,
    required this.hasLocation,
    required this.autofilled,
  });

  final CustomerHistory history;
  final bool hasLocation;
  final bool autofilled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDebt = history.totalDebt > 0;
    final color = hasDebt ? AppColors.danger : AppColors.success;

    final facts = <String>[
      '${history.orderCount} ta buyurtma',
      if (autofilled) 'ma\'lumotlari to\'ldirildi',
      if (hasLocation) 'manzil nuqtasi bor',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasDebt ? Icons.warning_amber_rounded : Icons.how_to_reg_rounded,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tanish mijoz',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  facts.join('  ·  '),
                  style: theme.textTheme.bodySmall,
                ),
                if (hasDebt)
                  Text(
                    'Yopilmagan qarz: ${fmtSom(history.totalDebt)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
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

class _DeliveryToggle extends StatelessWidget {
  const _DeliveryToggle({required this.value, required this.onChanged});

  final DeliveryType value;
  final ValueChanged<DeliveryType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: DeliveryType.values.map((type) {
        final selected = value == type;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: type == DeliveryType.values.first ? 8 : 0,
              left: type == DeliveryType.values.last ? 8 : 0,
            ),
            child: GestureDetector(
              onTap: () => onChanged(type),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.12)
                      : context.colorSurfaceMuted,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? AppColors.primary : Colors.transparent,
                    width: 1.4,
                  ),
                ),
                child: Text(
                  type.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppColors.primary
                        : context.colorTextSecondary,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
