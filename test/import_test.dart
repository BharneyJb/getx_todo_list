import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:getx_todo_list/app/data/import_item.dart';
import 'package:getx_todo_list/app/data/note_text.dart';
import 'package:getx_todo_list/app/data/plan_reader.dart';
import 'package:getx_todo_list/app/data/repeat.dart';

import 'support.dart';

void main() {
  Import read(String text) => readPlan(text, now: testNow);
  List<ImportItem> items(String text) => read(text).items;
  DateTime day(int month, int day, [int year = 2026]) =>
      DateTime(year, month, day);

  group('Plans written as text', () {
    test('have a day and time before each todo, and notes below', () {
      final plan = read('''
# Cyber class

- 2026-12-29 09:00 What cybersecurity is
  Protecting systems.

    indented
- 2026-12-29 11:30: The CIA triad
''');
      expect(plan.name, 'Cyber class');
      expect(plan.items, [
        ImportItem(
          'What cybersecurity is',
          due: day(12, 29),
          times: const [540],
          notes: 'Protecting systems.\n\n  indented',
        ),
        ImportItem('The CIA triad', due: day(12, 29), times: const [690]),
      ]);
    });

    test('can say dates and times in many ways', () {
      for (final (text, due, times) in [
        ('29 Dec 9am Read', day(12, 29), [540]),
        ('Tue 29 December 2026, 9:00 AM - Read', day(12, 29), [540]),
        ('December 29th at 9 am: Read', day(12, 29), [540]),
        ('Jan 5 6:00pm Read', day(1, 5, 2027), [1080]),
        ('5 January Read', day(1, 5, 2027), <int>[]),
        ('29/12/2026 14:00–15:00 Read', day(12, 29), [840]),
        ('2026-12-29T09:00:00 Read', day(12, 29), [540]),
        ('Tomorrow, 9am and 2pm: Read', day(12, 24), [540, 840]),
        ('Friday: Read', day(12, 25), <int>[]),
        ('today at 6 p.m. Read', day(12, 23), [1080]),
        ('29 Dec Read at 9:30', day(12, 29), [570]),
        ('6 PM Read', day(12, 23), [1080]),
        ('8 AM Read', day(12, 24), [480]),
      ]) {
        expect(items(text), [
          ImportItem('Read', due: due, times: times),
        ], reason: text);
      }
    });

    test('leave alone titles that only look like dates', () {
      for (final title in [
        'Read 3 chapters',
        '3 loads of washing',
        'Monday blues playlist',
        '10 a day of push-ups',
        'Marching band practice',
        '31/31/2026 is no day',
        'Sunscreen',
      ]) {
        expect(items(title), [ImportItem(title)], reason: title);
      }
    });

    test('can put a day above its todos', () {
      expect(
        items('Tue 29 Dec\n9:00 Read\n- Rest\n\n## Wed 30 Dec\n10am Run'),
        [
          ImportItem('Read', due: day(12, 29), times: const [540]),
          ImportItem('Rest', due: day(12, 29)),
          ImportItem('Run', due: day(12, 30), times: const [600]),
        ],
      );
    });

    test('can be a simple list, without what is ticked off', () {
      expect(items('Milk\nEggs'), const [
        ImportItem('Milk'),
        ImportItem('Eggs'),
      ]);
      expect(items('- [x] Milk\n- [ ] Eggs\n1. Tea'), const [
        ImportItem('Eggs'),
        ImportItem('Tea'),
      ]);
      expect(items(' \n\n'), isEmpty);
    });
  });

  test('Tables are read by the names of their columns', () {
    expect(
      items(
        'Subject,Start Date,Start Time,Description\r\n'
        '"Read, then rest",12/29/2026,9:00 AM,"One ""big""\r\nchapter"\r\n'
        ',,,\r\nRun,1/5/2027,,\r\n',
      ),
      [
        ImportItem(
          'Read, then rest',
          due: day(12, 29),
          times: const [540],
          notes: 'One "big"\nchapter',
        ),
        ImportItem('Run', due: day(1, 5, 2027)),
      ],
    );
    expect(items('title;date;time\nRead;5/1/2027;14:00'), [
      ImportItem('Read', due: day(1, 5, 2027), times: const [840]),
    ]);
  });

  group('Calendar files', () {
    String calendar(String events, [String before = '']) =>
        'BEGIN:VCALENDAR\r\nX-WR-CALNAME:Class\r\n$before'
                '$events\r\nEND:VCALENDAR'
            .replaceAll(RegExp('\r?\n'), '\r\n');
    String event(String lines) => 'BEGIN:VEVENT\n$lines\nEND:VEVENT\n';

    test('keep titles, notes and times', () {
      final plan = read(
        calendar(
          event(
            'DTSTART:20261229T090000\nSUMMARY:Memo 1\\, the CIA\n  triad\n'
            'DESCRIPTION:<b>Note to self</b>\\nC:\\\\Users &amp\\; more\n'
            'BEGIN:VALARM\nDESCRIPTION:Alarm\nEND:VALARM\n'
            'LOCATION:Zoom',
          ),
        ),
      );
      expect(plan.name, 'Class');
      expect(plan.items, [
        ImportItem(
          'Memo 1, the CIA triad',
          due: day(12, 29),
          times: const [540],
          notes: '**Note to self**\nC:\\Users & more\n\nWhere: Zoom',
        ),
      ]);
    });

    test('move times from other zones to this phone’s', () {
      const newYork =
          'BEGIN:VTIMEZONE\nTZID:NY\n'
          'BEGIN:STANDARD\nDTSTART:20071104T020000\nTZOFFSETTO:-0500\n'
          'RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU\nEND:STANDARD\n'
          'BEGIN:DAYLIGHT\nDTSTART:20070311T020000\nTZOFFSETTO:-0400\n'
          'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU\nEND:DAYLIGHT\n'
          'END:VTIMEZONE\n';
      for (final (start, utc) in [
        ('DTSTART:20270105T170000Z', DateTime.utc(2027, 1, 5, 17)),
        ('DTSTART;TZID=NY:20270105T120000', DateTime.utc(2027, 1, 5, 17)),
        ('DTSTART;TZID=NY:20270705T120000', DateTime.utc(2027, 7, 5, 16)),
        ('DTSTART;TZID=NY:20270314T120000', DateTime.utc(2027, 3, 14, 16)),
        ('DTSTART;TZID=NY:20270313T120000', DateTime.utc(2027, 3, 13, 17)),
      ]) {
        final here = utc.toLocal();
        final item = items(calendar(event('$start\nSUMMARY:Class'), newYork))
            .single;
        expect(item.due, DateTime(here.year, here.month, here.day));
        expect(item.times, [here.hour * 60 + here.minute], reason: start);
      }
    });

    test('repeat, from the next day that is left', () {
      ImportItem only(String rule) => items(
        calendar(event('DTSTART:20261201T180000\nSUMMARY:Class\nRRULE:$rule')),
      ).single;
      final weekly = only('FREQ=WEEKLY;BYDAY=TU,TH');
      expect(weekly.repeat, Repeat.weekly(const [2, 4]));
      expect(weekly.due, day(12, 24));
      final fortnightly = only('FREQ=WEEKLY;INTERVAL=2');
      expect(fortnightly.due, day(12, 29));
      expect(only('FREQ=MONTHLY').due, day(1, 1, 2027));
      final yearly = only('FREQ=YEARLY');
      expect((yearly.due, yearly.onlyOnce), (day(12, 1, 2027), true));
      expect(only('FREQ=MONTHLY;BYDAY=1TU').onlyOnce, isTrue);
    });

    test('that end become one todo for each day left', () {
      final found = items(
        calendar(
          event(
                'UID:a\nDTSTART:20261222T180000\nSUMMARY:Class\n'
                'RRULE:FREQ=DAILY;UNTIL=20261227T235959\n'
                'EXDATE:20261225T180000',
              ) +
              event(
                'UID:a\nRECURRENCE-ID:20261226T180000\n'
                'DTSTART:20261226T200000\nSUMMARY:Late class',
              ),
        ),
      );
      expect(
        [for (final item in found) (item.title, item.due!.day)],
        [('Class', 23), ('Class', 24), ('Late class', 26), ('Class', 27)],
      );
    });

    test('leave out what was cancelled', () {
      expect(
        items(
          calendar(
            event('DTSTART;VALUE=DATE:20261229\nSUMMARY:Off\nSTATUS:CANCELLED'),
          ),
        ),
        isEmpty,
      );
    });
  });

  test('Only text files are read', () {
    expect(textFrom(utf8.encode('\uFEFFMilk ₦')), 'Milk ₦');
    expect(textFrom([0xFF, 0xFE, 0x4D, 0]), 'M');
    expect(textFrom([0x50, 0x4B, 3, 4, 20, 0]), isNull);
    expect(textFrom(utf8.encode('%PDF-1.7')), isNull);
  });

  test('Notes keep bold words and links', () {
    expect(noteParts('**Go:** see https://a.com/b.'), [
      (text: 'Go:', bold: true, link: null),
      (text: ' see ', bold: false, link: null),
      (
        text: 'https://a.com/b',
        bold: false,
        link: Uri.parse('https://a.com/b'),
      ),
      (text: '.', bold: false, link: null),
    ]);
    expect(
      spokenLine('- **Go:** see https://www.a.com/b?c=1.'),
      'Go: see link to a.com.',
    );
    expect(
      notesFrom(
        '<p>Hi<br>there</p><ul><li>One</li></ul>'
        '<a href="https://a.com">the site</a>',
      ),
      'Hi\nthere\n\n- One\nthe site: https://a.com',
    );
    expect(notesFrom('if a < b and c > d'), 'if a < b and c > d');
  });
}
