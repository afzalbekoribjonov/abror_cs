bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool isToday(int millis) =>
    isSameDay(DateTime.fromMillisecondsSinceEpoch(millis), DateTime.now());

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime endOfDay(DateTime d) =>
    DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

DateTime endOfMonth(DateTime d) => endOfDay(DateTime(d.year, d.month + 1, 0));

bool isWithinRange(int millis, DateTime start, DateTime end) {
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  return !date.isBefore(start) && !date.isAfter(end);
}

/// O'zbekcha oy nomlari (1-oy = indeks 0).
const uzMonthNames = [
  'Yanvar',
  'Fevral',
  'Mart',
  'Aprel',
  'May',
  'Iyun',
  'Iyul',
  'Avgust',
  'Sentabr',
  'Oktabr',
  'Noyabr',
  'Dekabr',
];

/// Hafta kunlari (DateTime.weekday: 1=Dushanba).
const uzWeekdayNames = [
  'Dushanba',
  'Seshanba',
  'Chorshanba',
  'Payshanba',
  'Juma',
  'Shanba',
  'Yakshanba',
];

const uzWeekdayShortNames = ['Du', 'Se', 'Ch', 'Pa', 'Ju', 'Sh', 'Ya'];

/// "Sentabr 2026"
String monthLabel(DateTime d) => '${uzMonthNames[d.month - 1]} ${d.year}';

/// "3-sentabr"
String dayLabel(DateTime d) =>
    '${d.day}-${uzMonthNames[d.month - 1].toLowerCase()}';

/// "3-sentabr, chorshanba"
String dayWithWeekdayLabel(DateTime d) =>
    '${dayLabel(d)}, ${uzWeekdayNames[d.weekday - 1].toLowerCase()}';

/// "14:32"
String timeLabel(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
