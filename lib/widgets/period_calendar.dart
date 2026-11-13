import '../utils/date_utils.dart';

/// Statistika ko'rsatiladigan davr: bitta kun yoki butun oy.
///
/// Uni `PeriodPickerBar` (qarang: `period_picker.dart`) tanlaydi: "‹ ›"
/// tugmalari bilan oldingi/keyingi davrga o'tiladi, o'rtadagi sana
/// bosilsa kalendar ochiladi.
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

  /// Bitta kun.
  PeriodSelection.day(DateTime d)
      : month = startOfMonth(d),
        day = startOfDay(d);

  /// Butun kalendar oyi.
  PeriodSelection.month(DateTime m)
      : month = startOfMonth(m),
        day = null;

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

  bool get isMonth => day == null;

  bool get isToday => day != null && isSameDay(day!, DateTime.now());

  bool get isYesterday =>
      day != null &&
      isSameDay(day!, DateTime.now().subtract(const Duration(days: 1)));

  bool get isCurrentMonth {
    final now = DateTime.now();
    return isMonth && month.year == now.year && month.month == now.month;
  }

  /// Davr panelidagi qisqa nom: "Bugun", "Kecha", "3-noyabr, dushanba"
  /// yoki "Noyabr 2026".
  String get title {
    if (isToday) return 'Bugun';
    if (isYesterday) return 'Kecha';
    return label;
  }

  /// Davr panelida nom ostidagi izoh.
  String get caption {
    if (isToday || isYesterday) return dayWithWeekdayLabel(day!);
    if (!isMonth) return 'Tanlangan kun';
    return isCurrentMonth ? 'Joriy oy bo\'yicha' : 'Butun oy bo\'yicha';
  }

  /// Hisobot sarlavhalaridagi to'liq nom: "Bugun, 12-noyabr".
  String get fullLabel {
    if (isToday) return 'Bugun, ${dayLabel(day!)}';
    if (isYesterday) return 'Kecha, ${dayLabel(day!)}';
    return label;
  }

  /// Oldingi kun / oy.
  PeriodSelection previous() => isMonth
      ? PeriodSelection.month(DateTime(month.year, month.month - 1))
      : PeriodSelection.day(DateTime(day!.year, day!.month, day!.day - 1));

  /// Keyingi kun / oy.
  PeriodSelection next() => isMonth
      ? PeriodSelection.month(DateTime(month.year, month.month + 1))
      : PeriodSelection.day(DateTime(day!.year, day!.month, day!.day + 1));

  /// Keyingi davr kelajakdami (u yerda ma'lumot bo'lmaydi).
  bool get hasNext => !next().start.isAfter(DateTime.now());

  @override
  bool operator ==(Object other) =>
      other is PeriodSelection && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
