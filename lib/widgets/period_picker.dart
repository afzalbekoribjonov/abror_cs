import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart' hide isSameDay;

import '../layout/app_layout.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';
import 'period_calendar.dart' show PeriodSelection;

export 'period_calendar.dart' show PeriodSelection;

/// Sahifa tepasidagi davr paneli: tanlangan kun/oy va oldingi-keyingi
/// tugmalari. O'rtasi bosilsa kalendar ochiladi (telefonda pastdan
/// chiqadigan oyna, keng ekranda dialog).
///
/// Boshqariladigan vidjet - tanlov [selection] orqali beriladi va faqat
/// [onChanged] orqali o'zgaradi. Shu sabab ro'yxat qancha aylantirilsa
/// ham tanlov yo'qolmaydi.
class PeriodPickerBar extends StatelessWidget {
  const PeriodPickerBar({
    super.key,
    required this.selection,
    required this.onChanged,
    this.onDark = false,
  });

  final PeriodSelection selection;
  final ValueChanged<PeriodSelection> onChanged;

  /// Ko'k (gradient) fon ustida - shaffof "shisha" ko'rinish.
  final bool onDark;

  Future<void> _open(BuildContext context) async {
    final picked = await showPeriodPicker(context, initial: selection);
    if (picked != null && picked != selection) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = onDark ? Colors.white : context.colorTextPrimary;
    final muted = onDark ? Colors.white70 : context.colorTextSecondary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: onDark ? null : context.softShadow,
      ),
      child: Material(
        color: onDark
            ? Colors.white.withValues(alpha: 0.14)
            : context.colorSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: onDark
                ? Colors.white.withValues(alpha: 0.24)
                : context.colorBorder,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            _StepButton(
              icon: Icons.chevron_left_rounded,
              tooltip: selection.isMonth ? 'Oldingi oy' : 'Oldingi kun',
              onDark: onDark,
              onTap: () => onChanged(selection.previous()),
            ),
            Expanded(
              child: InkWell(
                onTap: () => _open(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: onDark
                              ? Colors.white.withValues(alpha: 0.18)
                              : AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          selection.isMonth
                              ? Icons.calendar_month_rounded
                              : Icons.today_rounded,
                          size: 18,
                          color: onDark
                              ? AppColors.brandLime
                              : theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    selection.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall
                                        ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: fg,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(Icons.expand_more_rounded,
                                    size: 18, color: muted),
                              ],
                            ),
                            Text(
                              selection.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontSize: 11.5, color: muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _StepButton(
              icon: Icons.chevron_right_rounded,
              tooltip: selection.isMonth ? 'Keyingi oy' : 'Keyingi kun',
              onDark: onDark,
              onTap:
                  selection.hasNext ? () => onChanged(selection.next()) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.onDark = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon),
      color: onDark ? Colors.white : context.colorTextPrimary,
      disabledColor: onDark ? Colors.white30 : context.colorBorder,
    );
  }
}

/// Davr tanlash oynasi. Tanlov bosilishi bilan oyna yopiladi - alohida
/// "Tasdiqlash" tugmasi kerak emas.
///
/// Telefonda pastdan chiqadi; keng ekranda (planshet, kompyuter) o'rtada
/// ixcham dialog bo'lib ochiladi - butun ekran eniga cho'zilmaydi.
Future<PeriodSelection?> showPeriodPicker(
  BuildContext context, {
  required PeriodSelection initial,
}) {
  final wide = AppLayout.isDesktop(context) ||
      MediaQuery.sizeOf(context).width >= Breakpoints.phoneColumnFrom;
  if (wide) {
    return showDialog<PeriodSelection>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.only(top: 18),
            child: _PeriodPickerSheet(initial: initial),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<PeriodSelection>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PeriodPickerSheet(initial: initial),
  );
}

class _PeriodPickerSheet extends StatefulWidget {
  const _PeriodPickerSheet({required this.initial});

  final PeriodSelection initial;

  @override
  State<_PeriodPickerSheet> createState() => _PeriodPickerSheetState();
}

class _PeriodPickerSheetState extends State<_PeriodPickerSheet> {
  late bool _dayMode = !widget.initial.isMonth;
  late DateTime _focusedDay = _clampToToday(widget.initial.day ??
      // Oy tanlangan bo'lsa kalendar o'sha oydan ochiladi.
      widget.initial.month);
  late int _year = widget.initial.month.year;

  static DateTime _clampToToday(DateTime d) {
    final today = startOfDay(DateTime.now());
    return d.isAfter(today) ? today : d;
  }

  void _pick(PeriodSelection selection) => Navigator.of(context).pop(selection);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Davrni tanlang',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            _ModeToggle(
              dayMode: _dayMode,
              onChanged: (v) => setState(() => _dayMode = v),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _QuickChip(
                  label: 'Bugun',
                  selected: widget.initial.isToday,
                  onTap: () => _pick(PeriodSelection.today()),
                ),
                _QuickChip(
                  label: 'Kecha',
                  selected: widget.initial.isYesterday,
                  onTap: () => _pick(PeriodSelection.day(
                      now.subtract(const Duration(days: 1)))),
                ),
                _QuickChip(
                  label: 'Shu oy',
                  selected: widget.initial.isCurrentMonth,
                  onTap: () => _pick(PeriodSelection.currentMonth()),
                ),
                _QuickChip(
                  label: 'O\'tgan oy',
                  selected: widget.initial == PeriodSelection.month(lastMonth),
                  onTap: () => _pick(PeriodSelection.month(lastMonth)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _dayMode
                  ? _buildDayCalendar(context, theme, now)
                  : _buildMonthGrid(context, theme, now),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayCalendar(
      BuildContext context, ThemeData theme, DateTime now) {
    final today = startOfDay(now);
    final primary = theme.colorScheme.primary;
    return TableCalendar(
      key: const ValueKey('day'),
      firstDay: DateTime(now.year - 3),
      lastDay: today,
      focusedDay: _focusedDay,
      currentDay: today,
      selectedDayPredicate: (d) =>
          widget.initial.day != null && isSameDay(d, widget.initial.day!),
      onDaySelected: (selected, _) => _pick(PeriodSelection.day(selected)),
      onPageChanged: (focused) => _focusedDay = focused,
      startingDayOfWeek: StartingDayOfWeek.monday,
      calendarFormat: CalendarFormat.month,
      availableCalendarFormats: const {CalendarFormat.month: 'Oy'},
      // Ro'yxat ichida emas, oynada turadi - surish faqat oylarni
      // almashtiradi.
      availableGestures: AvailableGestures.horizontalSwipe,
      rowHeight: 46,
      headerStyle: HeaderStyle(
        formatButtonVisible: false,
        titleCentered: true,
        leftChevronIcon:
            Icon(Icons.chevron_left_rounded, color: context.colorTextPrimary),
        rightChevronIcon:
            Icon(Icons.chevron_right_rounded, color: context.colorTextPrimary),
      ),
      daysOfWeekHeight: 24,
      calendarStyle: CalendarStyle(
        outsideDaysVisible: false,
        defaultTextStyle: TextStyle(
            color: context.colorTextPrimary, fontWeight: FontWeight.w600),
        weekendTextStyle: TextStyle(
            color: context.colorTextPrimary, fontWeight: FontWeight.w600),
        disabledTextStyle: TextStyle(color: context.colorBorder),
        selectedDecoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        selectedTextStyle:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        todayDecoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        todayTextStyle: TextStyle(
          color: primary,
          fontWeight: FontWeight.w800,
        ),
      ),
      calendarBuilders: CalendarBuilders(
        // Sarlavha va hafta kunlari o'zbekcha - `intl` lokalini
        // yuklamasdan, shu ikki builder orqali.
        headerTitleBuilder: (context, day) => Center(
          child: Text(monthLabel(day), style: theme.textTheme.titleSmall),
        ),
        dowBuilder: (context, day) => Center(
          child: Text(
            uzWeekdayShortNames[day.weekday - 1],
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: day.weekday == DateTime.sunday
                  ? AppColors.danger
                  : context.colorTextSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthGrid(BuildContext context, ThemeData theme, DateTime now) {
    return Column(
      key: const ValueKey('month'),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Oldingi yil',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed:
                  _year > now.year - 3 ? () => setState(() => _year--) : null,
            ),
            Expanded(
              child: Text(
                '$_year',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Keyingi yil',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed:
                  _year < now.year ? () => setState(() => _year++) : null,
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.4,
          children: [
            for (var m = 1; m <= 12; m++)
              _MonthCell(
                label: uzMonthNames[m - 1],
                selected: widget.initial.isMonth &&
                    widget.initial.month.year == _year &&
                    widget.initial.month.month == m,
                current: _year == now.year && m == now.month,
                enabled: !DateTime(_year, m).isAfter(now),
                onTap: () => _pick(PeriodSelection.month(DateTime(_year, m))),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.dayMode, required this.onChanged});

  final bool dayMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    Widget seg(String label, IconData icon, bool value) {
      final selected = dayMode == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? context.colorSurface : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected ? context.softShadow : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 17,
                    color: selected ? primary : context.colorTextSecondary),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: selected
                          ? context.colorTextPrimary
                          : context.colorTextSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          seg('Kun bo\'yicha', Icons.today_rounded, true),
          seg('Oy bo\'yicha', Icons.calendar_month_rounded, false),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.14)
          : context.colorSurfaceMuted,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? primary : Colors.transparent),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: selected ? primary : context.colorTextPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.label,
    required this.selected,
    required this.current,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool current;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final Color bg;
    final Color fg;
    if (selected) {
      bg = AppColors.primary;
      fg = Colors.white;
    } else if (current) {
      bg = AppColors.primary.withValues(alpha: 0.12);
      fg = primary;
    } else {
      bg = context.colorSurfaceMuted;
      fg = enabled ? context.colorTextPrimary : context.colorBorder;
    }
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
