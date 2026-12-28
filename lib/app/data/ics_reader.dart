import '../core/dates.dart';
import 'import_item.dart';
import 'note_text.dart';
import 'repeat.dart';

/// One line of a calendar file, like `DTSTART;TZID=Africa/Lagos:20270105T180000`.
typedef _Line = ({String name, Map<String, String> options, String value});
typedef _Block = Map<String, List<_Line>>;

/// Reads the events and to-dos in a calendar file (.ics).
Import readIcs(String text, {required DateTime now}) {
  // Long lines carry on after a line break and a space.
  final lines = text
      .replaceAll(RegExp(r'\n[ \t]'), '')
      .split('\n')
      .map(_line)
      .nonNulls;

  String? name;
  final events = <_Block>[];
  final zones = <String, List<_Block>>{};
  final open = <String>[];
  var block = <String, List<_Line>>{};
  var zone = <_Block>[];
  for (final line in lines) {
    if (line.name == 'BEGIN') {
      open.add(line.value.toUpperCase());
      if (const {
        'VEVENT',
        'VTODO',
        'STANDARD',
        'DAYLIGHT',
      }.contains(open.last)) {
        block = {};
      } else if (open.last == 'VTIMEZONE') {
        zone = [];
      }
    } else if (line.name == 'END') {
      if (open.isEmpty) continue;
      switch (open.removeLast()) {
        case 'VEVENT' || 'VTODO':
          events.add(block);
        case 'STANDARD' || 'DAYLIGHT':
          zone.add(block);
      }
    } else {
      switch (open.lastOrNull) {
        case 'VCALENDAR' when line.name == 'X-WR-CALNAME':
          name = _unescape(line.value);
        case 'VTIMEZONE' when line.name == 'TZID':
          zones[line.value] = zone;
        case 'VEVENT' || 'VTODO' || 'STANDARD' || 'DAYLIGHT':
          (block[line.name] ??= []).add(line);
      }
    }
  }

  // One day of a repeating event that was changed is an event of its own.
  final moved = <String, List<DateTime>>{};
  for (final event in events) {
    if (event['RECURRENCE-ID'] case [final day, ...]) {
      final time = _time(day, zones);
      if (time != null) {
        (moved[event['UID']?.first.value ?? ''] ??= []).add(dayOf(time.at));
      }
    }
  }
  final items = [
    for (final event in events)
      if (!const {
        'CANCELLED',
        'COMPLETED',
      }.contains(event['STATUS']?.first.value.toUpperCase()))
        ..._items(
          event,
          zones,
          dayOf(now),
          moved[event['UID']?.first.value ?? ''] ?? const [],
        ),
  ];
  int order(ImportItem item) => (item.due ?? DateTime(9999))
      .add(Duration(minutes: item.times.firstOrNull ?? 0))
      .millisecondsSinceEpoch;
  items.sort((a, b) => order(a).compareTo(order(b)));
  return (name: name, items: items);
}

Iterable<ImportItem> _items(
  _Block event,
  Map<String, List<_Block>> zones,
  DateTime today,
  List<DateTime> moved,
) sync* {
  String text(String name) => _unescape(event[name]?.first.value ?? '');
  final title = text('SUMMARY').replaceAll(RegExp(r'\s+'), ' ').trim();
  final start = event['DTSTART'] ?? event['DUE'];
  final time = start == null ? null : _time(start.first, zones);
  final notes = [
    notesFrom(text('DESCRIPTION')),
    if (text('LOCATION').trim() case final place when place.isNotEmpty)
      'Where: $place',
  ].where((part) => part.isNotEmpty).join('\n\n');

  ImportItem item(DateTime? day, {Repeat? repeat, bool onlyOnce = false}) =>
      ImportItem(
        title.isEmpty ? 'Untitled' : title,
        notes: notes,
        due: day,
        times: time == null || time.wholeDay
            ? const []
            : [time.at.hour * 60 + time.at.minute],
        repeat: repeat,
        onlyOnce: onlyOnce,
      );

  if (time == null) {
    yield item(null);
    return;
  }
  final first = dayOf(time.at);
  final rule = event.containsKey('RECURRENCE-ID')
      ? null
      : event['RRULE']?.first.value;
  if (rule == null) {
    yield item(first);
    return;
  }

  final parts = {
    for (final part in rule.toUpperCase().split(';'))
      if (part.split('=') case [final key, final value]) key: value,
  };
  final repeat = _repeat(parts, first);
  if (repeat == null) {
    yield item(
      parts['FREQ'] == 'YEARLY' ? _nextYearly(first, today) : first,
      onlyOnce: true,
    );
    return;
  }
  final until = _time((
    name: 'UNTIL',
    options: const {},
    value: parts['UNTIL'] ?? '',
  ), zones)?.at;
  final times = int.tryParse(parts['COUNT'] ?? '');
  final skipped = {
    ...moved,
    for (final line in event['EXDATE'] ?? const <_Line>[])
      for (final value in line.value.split(','))
        if (_time((name: line.name, options: line.options, value: value), zones)
            case final day?)
          dayOf(day.at),
  };
  if (until == null && times == null) {
    // Todos repeat for good, starting from the next day that is left.
    var day = repeat.from(first);
    while (day.isBefore(today) || skipped.contains(day)) {
      day = repeat.after(day);
    }
    yield item(day, repeat: repeat);
    return;
  }
  // It ends, so every day that's left becomes a todo.
  var day = repeat.from(first);
  for (
    var i = 0;
    i < (times ?? 5000) && (until == null || !day.isAfter(until));
    i++
  ) {
    if (!day.isBefore(today) && !skipped.contains(day)) yield item(day);
    day = repeat.after(day);
  }
}

/// How a todo would repeat, or null if it can't repeat that way.
Repeat? _repeat(Map<String, String> rule, DateTime first) {
  const names = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  final every = int.tryParse(rule['INTERVAL'] ?? '1') ?? 1;
  final days = rule['BYDAY']?.split(',');
  final weekdays = [
    for (final day in days ?? const <String>[]) names.indexOf(day) + 1,
  ];
  if (every < 1 || weekdays.contains(0) || rule.containsKey('BYSETPOS')) {
    return null;
  }
  switch (rule['FREQ']) {
    case 'DAILY':
      if (days == null) return Repeat.daily(every: every);
      return every == 1 ? Repeat.weekly(weekdays) : null;
    case 'WEEKLY':
      return Repeat.weekly(
        days == null ? [first.weekday] : weekdays,
        every: every,
      );
    case 'MONTHLY':
      final day = int.tryParse(rule['BYMONTHDAY'] ?? '${first.day}');
      if (days != null || day == null || day < 1) return null;
      return Repeat.monthly(day, every: every);
  }
  return null;
}

DateTime _nextYearly(DateTime first, DateTime today) {
  if (!first.isBefore(today)) return first;
  final here = DateTime(today.year, first.month, first.day);
  return here.isBefore(today)
      ? DateTime(today.year + 1, first.month, first.day)
      : here;
}

_Line? _line(String text) {
  // The value starts at the first colon that isn't inside quotes.
  final match = RegExp(r'^([\w-]+)((?:;[^=:;]+=(?:"[^"]*"|[^:;]*))*):(.*)$')
      .firstMatch(text);
  if (match == null) return null;
  return (
    name: match[1]!.toUpperCase(),
    options: {
      for (final option in RegExp(
        r';([^=]+)=("[^"]*"|[^;]*)',
      ).allMatches(match[2]!))
        option[1]!.toUpperCase(): option[2]!.replaceAll('"', ''),
    },
    value: match[3]!,
  );
}

String _unescape(String text) => text.replaceAllMapped(
  RegExp(r'\\(.)'),
  (match) => match[1] == 'n' || match[1] == 'N' ? '\n' : match[1]!,
);

/// A moment, as this phone's clock shows it.
({DateTime at, bool wholeDay})? _time(
  _Line line,
  Map<String, List<_Block>> zones,
) {
  final match = RegExp(r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)?(Z)?)?$')
      .firstMatch(line.value.trim());
  if (match == null) return null;
  int part(int i) => int.parse(match[i] ?? '0');
  if (match[4] == null) {
    return (at: DateTime(part(1), part(2), part(3)), wholeDay: true);
  }
  final there = DateTime.utc(part(1), part(2), part(3), part(4), part(5));
  if (match[7] != null) return (at: there.toLocal(), wholeDay: false);
  final offset = _offset(zones[line.options['TZID']] ?? const [], there);
  return (
    at: offset == null
        // No zone means wherever the phone is.
        ? DateTime(part(1), part(2), part(3), part(4), part(5))
        : there.subtract(offset).toLocal(),
    wholeDay: false,
  );
}

/// How far ahead of UTC a time zone is at a time on its own clocks.
Duration? _offset(List<_Block> zone, DateTime there) {
  ({DateTime from, Duration offset})? latest;
  for (final part in zone) {
    final start = RegExp(r'^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)')
        .firstMatch(part['DTSTART']?.first.value ?? '');
    final offset = RegExp(r'^([+-])(\d\d)(\d\d)')
        .firstMatch(part['TZOFFSETTO']?.first.value ?? '');
    if (start == null || offset == null) continue;
    final n = [for (var i = 1; i <= 5; i++) int.parse(start[i]!)];
    var from = DateTime.utc(n[0], n[1], n[2], n[3], n[4]);
    final rule = part['RRULE']?.first.value ?? '';
    final day = RegExp(r'BYDAY=(-?\d)(\w\w)').firstMatch(rule);
    final month = RegExp(r'BYMONTH=(\d+)').firstMatch(rule);
    if (day != null && month != null) {
      // Clocks change on a day like the last Sunday of a month, every year.
      DateTime change(int year) {
        final weekday =
            const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'].indexOf(day[2]!) +
            1;
        final nth = int.parse(day[1]!);
        final m = int.parse(month[1]!);
        if (nth > 0) {
          final first = DateTime.utc(year, m).weekday;
          return DateTime.utc(
            year,
            m,
            1 + (weekday - first) % 7 + 7 * (nth - 1),
            n[3],
            n[4],
          );
        }
        final last = DateTime.utc(year, m + 1, 0);
        return DateTime.utc(
          year,
          m,
          last.day - (last.weekday - weekday) % 7 + 7 * (nth + 1),
          n[3],
          n[4],
        );
      }

      if (there.year >= n[0]) {
        final here = change(there.year);
        from = here.isAfter(there) ? change(there.year - 1) : here;
      }
    }
    if (from.isAfter(there) && zone.length > 1) continue;
    if (latest == null || from.isAfter(latest.from)) {
      final minutes = int.parse(offset[2]!) * 60 + int.parse(offset[3]!);
      latest = (
        from: from,
        offset: Duration(minutes: offset[1] == '-' ? -minutes : minutes),
      );
    }
  }
  return latest?.offset;
}
