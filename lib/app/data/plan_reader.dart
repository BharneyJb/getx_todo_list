import 'dart:convert';

import '../core/dates.dart';
import 'ics_reader.dart';
import 'import_item.dart';

/// The most that comes across at once.
const maxImport = 300;

/// Turns the content of a file into text, or null if it isn't a text file.
String? textFrom(List<int> bytes) {
  // Excel, Word, zip and PDF files.
  for (final start in const [
    [0x50, 0x4B, 3, 4],
    [0x25, 0x50, 0x44, 0x46],
  ]) {
    if (bytes.length > 4 &&
        [for (final (i, byte) in start.indexed) bytes[i] == byte]
            .every((same) => same)) {
      return null;
    }
  }
  if (bytes.length > 1 && {bytes[0], bytes[1]}.containsAll({0xFE, 0xFF})) {
    final little = bytes[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
    ]);
  }
  if (bytes.contains(0)) return null;
  final text = utf8.decode(bytes, allowMalformed: true);
  return text.startsWith('\uFEFF') ? text.substring(1) : text;
}

/// Finds the todos in a calendar file, a table saved as CSV, or a plan written
/// as ordinary text.
Import readPlan(String text, {required DateTime now}) {
  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final found = text.contains('BEGIN:VCALENDAR')
      ? readIcs(text, now: now)
      : _readTable(text, now) ?? _readText(text, now);
  return found.items.length <= maxImport
      ? found
      : (name: found.name, items: found.items.sublist(0, maxImport));
}

// Plans written as text

final _bullet = RegExp(r'^(?:[-*•–]|\d{1,3}[.)])\s+');
final _box = RegExp(r'^\[([ xX])?\]\s*');

Import _readText(String text, DateTime now) {
  final dates = _DateReader(text, dayOf(now));
  final items = <ImportItem>[];
  String? name;

  // The heading that the lines below belong to.
  DateTime? day;
  var dayTimes = const <int>[];

  // The todo being read, and the lines of its notes so far.
  ImportItem? current;
  var notes = <String>[];
  // Whether it looked no different from a line of notes.
  var plain = false;

  void finish() {
    final item = current;
    if (item != null) {
      items.add(
        ImportItem(
          item.title,
          notes: _unindent(notes),
          due: item.due,
          times: item.times,
        ),
      );
    }
    current = null;
    notes = [];
  }

  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) {
      if (current != null) notes.add('');
      continue;
    }
    final indented = line.startsWith(RegExp(r'\s'));
    if (indented && current != null) {
      notes.add(line);
      continue;
    }
    var rest = line.trim();
    final heading = RegExp(r'^#{1,6}\s+').matchAsPrefix(rest);
    if (heading != null) rest = rest.substring(heading.end);
    final bullet = _bullet.matchAsPrefix(rest);
    if (bullet != null) rest = rest.substring(bullet.end);
    final box = _box.matchAsPrefix(rest);
    if (box != null) rest = rest.substring(box.end);

    final when = dates.read(rest);
    final dated = when.day != null || when.times.isNotEmpty;
    if (when.title.isEmpty && when.day != null) {
      finish();
      (day, dayTimes) = (when.day, when.times);
      continue;
    }
    if (heading != null && !dated) {
      finish();
      if (items.isEmpty) name ??= rest;
      (day, dayTimes) = (null, const []);
      continue;
    }
    if (current != null && !dated && bullet == null && !plain) {
      notes.add(line);
      continue;
    }
    finish();
    // Already ticked off.
    if (box?[1]?.toLowerCase() == 'x') {
      continue;
    }
    plain = !dated && bullet == null;
    final due = when.day ?? day;
    current = ImportItem(
      when.title.isEmpty ? rest : when.title,
      // A time on its own means today, or tomorrow once it has passed.
      due: due ?? (when.times.isEmpty ? null : dates.next(when.times, now)),
      times: when.times.isNotEmpty
          ? when.times
          : when.day == null
          ? dayTimes
          : const [],
    );
  }
  finish();
  return (name: name, items: items);
}

/// Takes off the spaces that every line starts with.
String _unindent(List<String> lines) {
  final spaces = [
    for (final line in lines)
      if (line.trim().isNotEmpty) line.length - line.trimLeft().length,
  ];
  if (spaces.isEmpty) return '';
  final least = spaces.reduce((a, b) => a < b ? a : b);
  return [
    for (final line in lines) line.trim().isEmpty ? '' : line.substring(least),
  ].join('\n').trim();
}

// Tables

const _columns = {
  'title': ['title', 'subject', 'todo', 'task', 'name', 'summary', 'event'],
  'date': ['date', 'start date', 'due date', 'due', 'day', 'start', 'when'],
  'time': ['time', 'start time', 'times', 'remind at', 'reminder', 'at'],
  'notes': ['notes', 'description', 'details', 'note', 'body'],
};

/// Reads a table if its first row names a title column, or returns null.
Import? _readTable(String text, DateTime now) {
  final first = text.trimLeft().split('\n').first;
  for (final comma in const [',', ';', '\t']) {
    if (!first.contains(comma)) continue;
    final rows = _rows(text.trimLeft(), comma);
    final names = [for (final cell in rows.first) cell.trim().toLowerCase()];
    int column(String kind) {
      for (final name in _columns[kind]!) {
        if (names.contains(name)) return names.indexOf(name);
      }
      return -1;
    }

    final (title, date, time, notes) = (
      column('title'),
      column('date'),
      column('time'),
      column('notes'),
    );
    if (title == -1 || (date == -1 && time == -1 && notes == -1)) continue;
    String cell(List<String> row, int column) =>
        column == -1 || column >= row.length ? '' : row[column].trim();
    final dates = _DateReader(
      [for (final row in rows) cell(row, date)].join('\n'),
      dayOf(now),
    );
    return (
      name: null,
      items: [
        for (final row in rows.skip(1))
          if (cell(row, title).isNotEmpty)
            () {
              final day = dates.read(cell(row, date));
              final times = dates.read(cell(row, time)).times;
              final at = times.isEmpty ? day.times : times;
              return ImportItem(
                cell(row, title),
                notes: cell(row, notes),
                due: day.day ?? (at.isEmpty ? null : dates.next(at, now)),
                times: at,
              );
            }(),
      ],
    );
  }
  return null;
}

/// Splits CSV into cells. Quoted ones can hold commas and new lines.
List<List<String>> _rows(String text, String comma) {
  final rows = <List<String>>[[]];
  final cell = StringBuffer();
  var quoted = false;
  void end() {
    rows.last.add(cell.toString());
    cell.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write(char);
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
    } else if (char == comma) {
      end();
    } else if (char == '\n') {
      end();
      rows.add([]);
    } else {
      cell.write(char);
    }
  }
  end();
  return rows;
}

// Dates and times

typedef _When = ({DateTime? day, List<int> times, String title});

/// Finds the day and times at the start of a line, in the ways people write
/// them.
class _DateReader {
  final DateTime today;

  /// Whether 5/1 is the first of May, going by the other dates around it.
  final bool _monthFirst;

  _DateReader(String all, this.today) : _monthFirst = _guessMonthFirst(all);

  static const _months = 'jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec';
  static const _monthEnd =
      r'(?:uary|ruary|ch|il|e|y|ust|t|tember|ober|ember)?\.?';
  static const _days = 'mon|tue|wed|thu|fri|sat|sun';
  static const _dayEnd = r'(?:day|sday|nesday|rsday|urday|s|rs|r)?\.?';
  static const _weekday = '(?:(?:$_days)$_dayEnd,?\\s+)?';

  static RegExp _at(String pattern) => RegExp(pattern, caseSensitive: false);

  static final _iso = _at(r'(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)');
  static final _slashes = _at(
    '$_weekday(\\d{1,2})[/.](\\d{1,2})[/.](\\d{4}|\\d{2})(?!\\d)',
  );
  static final _dayMonth = _at(
    '$_weekday(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($_months)$_monthEnd'
    r'\b(?:,?\s+(\d{4})\b)?',
  );
  static final _monthDay = _at(
    '$_weekday($_months)$_monthEnd\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?!:)'
    r'(?:,?\s+(\d{4})\b)?',
  );
  // A title can start with one of these, so something has to set them apart.
  static final _word = _at(
    '(?:(today|tomorrow)|($_days)$_dayEnd)'
    r'(?=\s*(?:$|[-–—:|,]|(?:at\s+)?\d{1,2}(?:[:.]\d{2}|\s*[ap]\.?m)))',
  );
  static const _timePattern =
      r'(\d{1,2})(?:[:.](\d{2}))?(?::\d{2})?\s*([ap])?(?:\.?m\b\.?)?';
  static final _time = _at('(?:at\\s+|@\\s*|T)?$_timePattern(?![\\d/])');
  static final _until = _at('\\s*(?:-|–|—|to|until)\\s*$_timePattern(?!\\d)');
  static final _and = _at(r'\s*(?:,|;|&|\+|and\b)\s*');
  static final _gap = RegExp(r'^[\s\-–—:|·,]+');
  static final _timeAtEnd = _at('\\s*(?:,|\\bat|@)\\s+$_timePattern\$');

  static bool _guessMonthFirst(String all) {
    var monthFirst = false;
    for (final match in _slashes.allMatches(all)) {
      if (int.parse(match[1]!) > 12) return false;
      if (int.parse(match[2]!) > 12) monthFirst = true;
    }
    return monthFirst;
  }

  /// The next time the clock says the first of [times].
  DateTime next(List<int> times, DateTime now) =>
      times.first > now.hour * 60 + now.minute ? today : addDays(today, 1);

  _When read(String line) {
    var rest = line.trim();
    void drop(int length) =>
        rest = rest.substring(length).replaceFirst(_gap, '');

    final found = _day(rest);
    if (found != null) drop(found.length);
    final times = <int>{};
    while (true) {
      final match = _time.matchAsPrefix(rest);
      final time = match == null ? null : _minutes(match);
      if (time == null) break;
      times.add(time);
      var end = match!.end;
      final until = _until.matchAsPrefix(rest, end);
      if (until != null && _minutes(until) != null) end = until.end;
      final and = _and.matchAsPrefix(rest, end);
      final another = and == null ? null : _time.matchAsPrefix(rest, and.end);
      if (another != null && _minutes(another) != null) {
        rest = rest.substring(and!.end);
      } else {
        drop(end);
        break;
      }
    }
    if (times.isEmpty) {
      final match = _timeAtEnd.firstMatch(rest);
      final time = match == null ? null : _minutes(match);
      if (time != null) {
        times.add(time);
        rest = rest.substring(0, match!.start);
      }
    }
    return (day: found?.day, times: times.toList()..sort(), title: rest.trim());
  }

  /// Null for a number that isn't clearly a time.
  int? _minutes(Match match) {
    var hour = int.parse(match[1]!);
    final minute = int.parse(match[2] ?? '0');
    final half = match[3]?.toLowerCase();
    // "9 a" is no time, only "9 am".
    final marked =
        half != null && RegExp('m', caseSensitive: false).hasMatch(match[0]!);
    if (half != null && !marked || !marked && match[2] == null) return null;
    if (marked) {
      if (hour < 1 || hour > 12) return null;
      hour = hour % 12 + (half == 'p' ? 12 : 0);
    }
    return hour > 23 || minute > 59 ? null : hour * 60 + minute;
  }

  ({DateTime day, int length})? _day(String text) {
    ({DateTime day, int length})? make(Match match, int? y, int m, int d) {
      final day = DateTime(y ?? today.year, m, d);
      if (day.month != m || day.day != d) return null;
      // Without a year, it means the closest one that isn't long gone.
      final passed = y == null && day.isBefore(addDays(today, -180));
      return (
        day: passed ? DateTime(today.year + 1, m, d) : day,
        length: match.end,
      );
    }

    int month(String name) =>
        _months.split('|').indexOf(name.substring(0, 3).toLowerCase()) + 1;

    if (_iso.matchAsPrefix(text) case final match?) {
      return make(
        match,
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
    }
    if (_slashes.matchAsPrefix(text) case final match?) {
      final (a, b, year) = (
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
      final (m, d) = _monthFirst ? (a, b) : (b, a);
      return make(match, year < 100 ? 2000 + year : year, m, d);
    }
    if (_dayMonth.matchAsPrefix(text) case final match?) {
      return make(
        match,
        int.tryParse(match[3] ?? ''),
        month(match[2]!),
        int.parse(match[1]!),
      );
    }
    if (_monthDay.matchAsPrefix(text) case final match?) {
      return make(
        match,
        int.tryParse(match[3] ?? ''),
        month(match[1]!),
        int.parse(match[2]!),
      );
    }
    if (_word.matchAsPrefix(text) case final match?) {
      final DateTime day;
      if (match[1] != null) {
        day = addDays(today, match[1]!.toLowerCase() == 'today' ? 0 : 1);
      } else {
        final weekday = _days.split('|').indexOf(match[2]!.toLowerCase()) + 1;
        day = addDays(today, (weekday - today.weekday) % 7);
      }
      return (day: day, length: match.end);
    }
    return null;
  }
}
