import 'package:get/get.dart';

import '../core/dates.dart';
import '../data/device.dart';
import '../data/import_item.dart';
import '../data/note_text.dart';
import '../data/storage.dart';
import '../data/todo.dart';
import 'task_controller.dart';

const calendarsKey = 'calendars';

/// What the app last saw of an event, and the todo it became.
typedef LinkedEvent = ({int todoId, DateTime start, String seen});

/// A calendar whose events keep turning into todos on a task.
class CalendarLink {
  final String calendarId, name;

  /// Only events with these words in the title come across. Empty means all.
  final String words;
  final int taskId;

  /// Every event that has come across, by its id. One whose todo is gone was
  /// deleted by the person, so it shouldn't come back.
  final Map<String, LinkedEvent> events;

  const CalendarLink({
    required this.calendarId,
    required this.name,
    required this.taskId,
    this.words = '',
    this.events = const {},
  });

  CalendarLink withEvents(Map<String, LinkedEvent> events) => CalendarLink(
    calendarId: calendarId,
    name: name,
    words: words,
    taskId: taskId,
    events: events,
  );

  bool wants(CalendarEvent event) =>
      event.title.toLowerCase().contains(words.toLowerCase());

  factory CalendarLink.fromJson(Map<String, dynamic> json) => CalendarLink(
    calendarId: json['calendar'],
    name: json['name'],
    words: json['words'] ?? '',
    taskId: json['task'],
    events: {
      for (final MapEntry(:key, :value)
          in (json['events'] as Map<String, dynamic>).entries)
        key: (
          todoId: value['todo'],
          start: DateTime.parse(value['start']),
          seen: value['seen'],
        ),
    },
  );

  Map<String, dynamic> toJson() => {
    'calendar': calendarId,
    'name': name,
    'words': words,
    'task': taskId,
    'events': {
      for (final MapEntry(:key, :value) in events.entries)
        key: {
          'todo': value.todoId,
          'start': value.start.toIso8601String(),
          'seen': value.seen,
        },
    },
  };
}

/// Keeps linked calendars and their todos the same. Calendars are only read,
/// never changed.
class CalendarController extends GetxController {
  /// How many days of a calendar to look at.
  static const daysAhead = 60;

  /// When to remind someone of an event that lasts all day.
  static const wholeDayAt = 9 * 60;

  final _storage = Get.find<StorageService>();
  final _device = Get.find<DeviceService>();
  final _tasks = Get.find<TaskController>();

  final links = <CalendarLink>[].obs;
  bool _updating = false;

  bool get supported => _device.supported;

  @override
  void onInit() {
    super.onInit();
    links.assignAll([
      for (final link in _storage.readJson(calendarsKey) ?? const [])
        CalendarLink.fromJson(link),
    ]);
    ever(links, (_) => _storage.writeJson(calendarsKey, links));
    updateAll();
  }

  /// The events that a link would bring across now, or null if the calendar
  /// can't be read.
  Future<List<CalendarEvent>?> eventsOf(String calendarId) => _device.events(
    calendarId,
    _tasks.today,
    addDays(_tasks.today, daysAhead),
  );

  Future<void> link(CalendarLink link) async {
    links.add(link);
    await updateAll();
  }

  /// Stops following a calendar. Its todos stay.
  void unlink(CalendarLink link) => links.remove(link);

  /// Looks for changes in every linked calendar.
  Future<void> updateAll() async {
    if (_updating || links.isEmpty || !supported) return;
    _updating = true;
    try {
      final calendars = await _device.calendars();
      // Without permission there is no telling what has changed.
      if (calendars == null) return;
      final ids = {for (final calendar in calendars) calendar.id};
      for (final link in [...links]) {
        // An account that was signed out may come back.
        if (!ids.contains(link.calendarId)) continue;
        final events = await eventsOf(link.calendarId);
        final index = links.indexOf(link);
        if (events == null || index == -1) continue;
        // Its task was deleted, which can still be undone.
        if (_tasks.taskById(link.taskId) == null) continue;
        links[index] = link.withEvents(_update(link, events));
      }
    } finally {
      _updating = false;
    }
  }

  Map<String, LinkedEvent> _update(
    CalendarLink link,
    List<CalendarEvent> events,
  ) {
    final (now, today) = (_tasks.now(), _tasks.today);
    final days = <String, List<CalendarEvent>>{};
    for (final event in events.where(link.wants)) {
      if (dayOf(event.start).isBefore(today)) continue;
      (days[event.id] ??= []).add(event);
    }
    final known = <String, LinkedEvent>{};
    final (add, change, remove) = (<Todo>[], <Todo>[], <Todo>[]);

    for (final MapEntry(key: id, value: all) in days.entries) {
      final before = link.events[id];
      final old = before == null ? null : _tasks.itemById(before.todoId)?.todo;
      if (before != null && old == null) {
        known[id] = before;
        continue;
      }
      // One that repeats has a single todo, for its next day.
      final next = all.firstWhereOrNull((event) {
        if (old == null) return event.wholeDay || event.start.isAfter(now);
        return !old.done || dayOf(event.start).isAfter(dayOf(before!.start));
      });
      if (next == null) {
        if (before != null) known[id] = before;
        continue;
      }
      final item = ImportItem(
        next.title.trim().isEmpty ? 'Untitled' : next.title.trim(),
        notes: notesFrom(next.notes),
        due: dayOf(next.start),
        times: [
          next.wholeDay ? wholeDayAt : next.start.hour * 60 + next.start.minute,
        ],
      );
      final todo = item.toTodo();
      final seen = _summary(item);
      if (old == null || old.done) {
        add.add(todo);
        known[id] = (todoId: todo.id, start: next.start, seen: seen);
      } else {
        // Anything changed here stays, until the calendar changes too.
        if (before!.seen != seen) {
          change.add(
            old.edited(
              title: todo.title,
              notes: todo.notes,
              due: todo.due,
              times: todo.times,
              repeat: old.repeat,
            ),
          );
        }
        known[id] = (todoId: old.id, start: next.start, seen: seen);
      }
    }

    // Gone from the calendar before it happened.
    for (final MapEntry(key: id, value: before) in link.events.entries) {
      if (days.containsKey(id) || !before.start.isAfter(now)) continue;
      final todo = _tasks.itemById(before.todoId)?.todo;
      if (todo != null && !todo.done) remove.add(todo);
    }
    _tasks.changeTodos(link.taskId, add: add, change: change, remove: remove);
    return known;
  }

  /// A short stand-in for everything the app takes from an event.
  static String _summary(ImportItem item) {
    var hash = 0x811c9dc5;
    for (final unit in '${item.props}'.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}
