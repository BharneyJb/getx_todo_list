import 'dart:math';

import 'package:equatable/equatable.dart';

import '../core/dates.dart';
import 'repeat.dart';
import 'voice_note.dart';

final _random = Random();

/// Ids double as Android notification ids, which must fit in 31 bits.
/// The first few are left for messages that aren't about a todo.
int newId() => 100 + _random.nextInt(0x7fffffff - 100);

/// One small step towards finishing a [Task].
///
/// One that repeats is never done for good. Completing it moves it on to its
/// next day and remembers the day it was done.
class Todo extends Equatable {
  /// How many of a repeating todo's days to remember.
  static const maxDoneDays = 400;

  final int id;
  final String title;

  /// Anything worth reading when it's time to do it. See note_text.dart.
  final String notes;

  /// The day it is due, with no time of day.
  final DateTime? due;

  /// When to send reminders on the due day, in minutes after midnight, sorted.
  final List<int> times;
  final Repeat? repeat;

  /// One more reminder, asked for from an earlier one.
  final DateTime? snoozedTo;

  /// When it was completed, or null while it is still to do.
  final DateTime? doneAt;

  /// The days a repeating todo was done on, oldest first.
  final List<DateTime> doneDays;

  /// The next day of a repeating todo that has just been done. Until then
  /// there's nothing to do.
  final DateTime? restingUntil;

  /// Oldest first.
  final List<VoiceNote> voiceNotes;

  const Todo({
    required this.id,
    required this.title,
    this.notes = '',
    this.due,
    this.times = const [],
    this.repeat,
    this.snoozedTo,
    this.doneAt,
    this.doneDays = const [],
    this.restingUntil,
    this.voiceNotes = const [],
  });

  factory Todo.create(
    String title, {
    String notes = '',
    DateTime? due,
    int? remindAt,
    List<int> times = const [],
    Repeat? repeat,
  }) => Todo(
    id: newId(),
    title: title,
    notes: notes,
    due: due,
    times: [?remindAt, ...times],
    repeat: repeat,
  );

  Todo _copy({
    String? title,
    String? notes,
    DateTime? Function()? due,
    List<int>? times,
    Repeat? Function()? repeat,
    DateTime? Function()? snoozedTo,
    DateTime? Function()? doneAt,
    List<DateTime>? doneDays,
    DateTime? Function()? restingUntil,
    List<VoiceNote>? voiceNotes,
  }) => Todo(
    id: id,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    due: due == null ? this.due : due(),
    times: times ?? this.times,
    repeat: repeat == null ? this.repeat : repeat(),
    snoozedTo: snoozedTo == null ? this.snoozedTo : snoozedTo(),
    doneAt: doneAt == null ? this.doneAt : doneAt(),
    doneDays: doneDays ?? this.doneDays,
    restingUntil: restingUntil == null ? this.restingUntil : restingUntil(),
    voiceNotes: voiceNotes ?? this.voiceNotes,
  );

  bool get done => doneAt != null;

  /// The first reminder of the day.
  int? get remindAt => times.firstOrNull;

  /// Whether there is nothing to do for now: it's done, or it repeats and has
  /// been done until its next day.
  bool settledOn(DateTime today) =>
      done || (restingUntil != null && restingUntil!.isAfter(today));

  /// Whether it was done on [day].
  bool wasDoneOn(DateTime day) => repeat == null
      ? doneAt != null && dayOf(doneAt!) == day
      : doneDays.contains(day);

  bool isMissed(DateTime today) => !done && due != null && due!.isBefore(today);

  Todo completed(DateTime? when) =>
      _copy(doneAt: () => when, snoozedTo: when == null ? null : () => null);

  /// A repeating todo once it has been done at [when].
  Todo movedOn(DateTime when) {
    final today = dayOf(when);
    final from = due != null && due!.isAfter(today) ? due! : today;
    final days = [...doneDays, today];
    final next = repeat!.after(from);
    return _copy(
      due: () => next,
      restingUntil: () => next,
      snoozedTo: () => null,
      doneDays: days.sublist(max(0, days.length - maxDoneDays)),
    );
  }

  /// A repeating todo as it was before it was last done.
  Todo movedBack() => _copy(
    due: () => doneDays.last,
    restingUntil: () => null,
    doneDays: doneDays.sublist(0, doneDays.length - 1),
  );

  Todo edited({
    required String title,
    required String notes,
    required DateTime? due,
    required List<int> times,
    required Repeat? repeat,
  }) => _copy(
    title: title,
    notes: notes,
    due: () => due,
    times: times,
    repeat: () => repeat,
    snoozedTo: () => null,
    restingUntil: due == this.due && repeat == this.repeat ? null : () => null,
  );

  /// The same todo with other voice notes, or with what was said in one.
  Todo withVoice({
    String? title,
    String? notes,
    required List<VoiceNote> voiceNotes,
  }) => _copy(title: title, notes: notes, voiceNotes: voiceNotes);

  /// The same todo on another day.
  Todo movedTo(DateTime day) =>
      _copy(due: () => day, snoozedTo: () => null, restingUntil: () => null);

  /// The same todo, to be reminded of at [time].
  Todo plannedFor(DateTime time) => _copy(
    due: () => dayOf(time),
    times: [time.hour * 60 + time.minute],
    snoozedTo: () => null,
  );

  /// The same todo, with one more reminder at [time].
  Todo snoozed(DateTime time) => _copy(
    // A repeating todo keeps its own days.
    due: repeat == null ? () => dayOf(time) : null,
    snoozedTo: () => time,
  );

  factory Todo.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) =>
        json[key] == null ? null : DateTime.parse(json[key]);
    return Todo(
      id: json['id'] ?? newId(),
      title: json['title'],
      notes: json['notes'] ?? '',
      due: date('due'),
      // There used to be only one.
      times: List<int>.from(json['times'] ?? [?json['remindAt']]),
      repeat: json['due'] == null ? null : Repeat.fromJson(json['repeat']),
      snoozedTo: date('snoozedTo'),
      // The first version of the app only saved whether a todo was done.
      doneAt: json['done'] == true ? date('doneAt') ?? DateTime(2000) : null,
      doneDays: [
        for (final day in json['doneDays'] ?? const []) DateTime.parse(day),
      ],
      restingUntil: date('restingUntil'),
      voiceNotes: [
        for (final note in json['voiceNotes'] ?? const [])
          VoiceNote.fromJson(note),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (notes.isNotEmpty) 'notes': notes,
    'done': done,
    if (due != null) 'due': dayKey(due!),
    if (times.isNotEmpty) 'times': times,
    if (repeat != null) 'repeat': repeat!.toJson(),
    if (snoozedTo != null) 'snoozedTo': snoozedTo!.toIso8601String(),
    if (done) 'doneAt': doneAt!.toIso8601String(),
    if (doneDays.isNotEmpty)
      'doneDays': [for (final day in doneDays) dayKey(day)],
    if (restingUntil != null) 'restingUntil': dayKey(restingUntil!),
    if (voiceNotes.isNotEmpty) 'voiceNotes': voiceNotes,
  };

  @override
  List<Object?> get props => [
    id,
    title,
    notes,
    due,
    times,
    repeat,
    snoozedTo,
    doneAt,
    doneDays,
    restingUntil,
    voiceNotes,
  ];
}
