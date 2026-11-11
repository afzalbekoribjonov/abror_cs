import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart' hide isSameDay;

import '../theme/app_colors.dart';
import '../utils/date_utils.dart';

/// Statistika ko'rsatiladigan davr: ko'rinib turgan oy, yoki shu oy
/// ichidan tanlangan bitta kun.
///
/// Kalendardan kun tanlansa faqat o'sha kun hisoblanadi, o'sha kun
/// qayta bosilsa butun oyga qaytadi.
class PeriodSelection {
  const PeriodSelection({required this.month, this.day});

  /// Butun joriy oy.
  PeriodSelection.currentMonth()
      : month = startOfMonth(DateTime.now()),
        day = null;

  /// Faqat bugungi kun - hisobot ekranlari shundan boshlanadi.
  PeriodSelection.today()
      : month = startOfMonth(DateTime.now()),
        day = startOfDay(DateTime.now());

  /// Kalendarda ko'rinib turgan oy (oyning 1-kuni).
  final DateTime month;

  /// Tanlangan kun - null bo'lsa butun oy hisoblanadi.
  final DateTime? day;

  bool get isDay => day != null;

  DateTime get start => day == null ? startOfMonth(month) : startOfDay(day!);
  DateTime get end => day == null ? endOfMonth(month) : endOfDay(day!);

  /// Banner sarlavhasi: "Sentabr 2026" yoki "3-sentabr, chorshanba".
  String get label =>
      day == null ? monthLabel(month) : dayWithWeekdayLabel(day!);

  /// Sarlavha ostidagi qisqa izoh.
  String get hint => day == null
      ? 'Butun oy bo\'yicha'
      : (isSameDay(day!, DateTime.now())
          ? 'Bugungi kun bo\'yicha'
          : 'Tanlangan kun bo\'yicha');

  @override
  bool operator ==(Object other) =>
      other is PeriodSelection && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Davr tanlash kalendari. Oldingi "Kunlik / Haftalik / Oylik" tugmalari
/// olib tashlangan - endi davrni faqat kalendarning o'zi belgilaydi:
/// oyni varaqlash butun oy statistikasini, kun bosish esa o'sha kunning
/// statistikasini beradi.
///
/// Tanlov widget ichida SAQLANMAYDI - uni ochgan ekran saqlaydi va
/// [value] orqali uzatadi. Sababi: kalendar uzun ro'yxat ichida turadi,
/// pastga aylantirilganda Flutter uni tarkibdan chiqarib yuboradi. Ilgari
/// tanlov shu yerda turgani uchun, tepaga qaytilganda kalendar qaytadan
/// tug'ilib, tanlangan kun yo'qolib ketardi.
class PeriodCalendar extends StatefulWidget {
  const PeriodCalendar({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PeriodSelection value;
  final ValueChanged<PeriodSelection> onChanged;

  @override
  State<PeriodCalendar> createState() => _PeriodCalendarState();
}

class _PeriodCalendarState extends State<PeriodCalendar>
    with AutomaticKeepAliveClientMixin {
  late DateTime _focusedDay = _focusFor(widget.value);

  /// Kalendar standart holatda YOPIQ - ekranda faqat tanlangan sana
  /// turadi, u bosilganda ochiladi.
  bool _expanded = false;

  // Ro'yxat aylantirilganda ochiq kalendar yopilib qolmasligi uchun.
  @override
  bool get wantKeepAlive => true;

  static DateTime _focusFor(PeriodSelection value) => value.day ?? value.month;

  @override
  void didUpdateWidget(PeriodCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Davr tashqaridan o'zgarsa kalendar o'sha oyga o'tadi. Bir oyning
    // ichidagi o'zgarishda sahifa qayta surilmaydi.
    final target = _focusFor(widget.value);
    if (target.year != _focusedDay.year || target.month != _focusedDay.month) {
      _focusedDay = target;
    }
  }

  void _emit(PeriodSelection selection) {
    if (selection == widget.value) return;
    widget.onChanged(selection);
  }

  void _onDaySelected(DateTime selected, DateTime focused) {
    final current = widget.value.day;
    setState(() {
      _focusedDay = focused;
      // Kun tanlandi - kalendar o'zi yopiladi va statistika ko'rinadi.
      _expanded = false;
    });
    _emit(PeriodSelection(
      month: startOfMonth(focused),
      // Tanlangan kun qayta bosilsa - butun oyga qaytadi.
      day: (current != null && isSameDay(current, selected))
          ? null
          : startOfDay(selected),
    ));
  }

  void _onPageChanged(DateTime focused) {
    final month = startOfMonth(focused);
    final day = widget.value.day;
    // Boshqa oyga o'tilganda oldingi oyning tanlangan kuni qolib
    // ketmasligi kerak - aks holda ko'rinayotgan oy bilan raqamlar mos
    // kelmay qolardi.
    final keepDay =
        day != null && day.year == month.year && day.month == month.month;
    setState(() => _focusedDay = focused);
    _emit(PeriodSelection(month: month, day: keepDay ? day : null));
  }

  void _resetToMonth() =>
      _emit(PeriodSelection(month: startOfMonth(widget.value.month)));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _CollapsedBar(
            label: widget.value.label,
            expanded: _expanded,
            onTap: () => setState(() => _expanded = !_expanded),
          ),
          // Kalendar yopiq turadi - ekranning katta qismini egallamasligi
          // uchun. Sana ustiga bosilganda ochiladi.
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            firstChild: const SizedBox(width: double.infinity),
            secondChild: _buildCalendar(context, theme),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, ThemeData theme) {
    final now = DateTime.now();
    final day = widget.value.day;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Column(
        children: [
          TableCalendar(
            firstDay: DateTime(now.year - 2),
            lastDay: DateTime(now.year + 1, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (d) => day != null && isSameDay(d, day),
            onDaySelected: _onDaySelected,
            onPageChanged: _onPageChanged,
            startingDayOfWeek: StartingDayOfWeek.monday,
            calendarFormat: CalendarFormat.month,
            availableCalendarFormats: const {CalendarFormat.month: 'Oy'},
            headerStyle: const HeaderStyle(
              formatButtonVisible: false,
              titleCentered: true,
            ),
            calendarStyle: CalendarStyle(
              outsideDaysVisible: false,
              selectedDecoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              todayDecoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              todayTextStyle: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            calendarBuilders: CalendarBuilders(
              // Sarlavha va hafta kunlari o'zbekcha - `intl` lokalini
              // yuklamasdan, shu ikki builder orqali.
              headerTitleBuilder: (context, day) => Center(
                child: Text(
                  monthLabel(day),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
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
          ),
          if (day != null)
            TextButton.icon(
              onPressed: _resetToMonth,
              icon: const Icon(Icons.close_rounded, size: 16),
              label: Text('${monthLabel(widget.value.month)} - butun oy'),
            ),
        ],
      ),
    );
  }
}

/// Yopiq holatdagi qator: tanlangan sana + ochish belgisi.
class _CollapsedBar extends StatelessWidget {
  const _CollapsedBar({
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_rounded,
                size: 19, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              expanded ? 'Yopish' : 'O\'zgartirish',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: const Icon(Icons.expand_more_rounded,
                  size: 20, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
