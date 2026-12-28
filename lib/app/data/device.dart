import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../core/dates.dart';

/// A file someone chose, or shared with the app.
typedef PickedFile = ({String name, Uint8List bytes});

typedef PhoneCalendar = ({String id, String name, String account});

/// One day of a calendar event. All the days of one that repeats share an [id].
typedef CalendarEvent = ({
  String id,
  String title,
  String notes,
  DateTime start,
  bool wholeDay,
});

/// Reading a new part aloud, reaching the end, or being cut off by a call or
/// another app. The native code sends these names.
enum SpeechNews { speaking, spoken, stopped }

/// How loud it is while recording, a recording that the phone ended, or one that
/// has been played to the end.
enum VoiceNews { level, cutOff, played }

/// The parts of the phone that files, calendars and speech come from. Device.kt
/// and Device.swift do the work.
class DeviceService extends GetxService {
  static const _phone = MethodChannel('pebbly/device');

  /// The latest file that another app opened or shared with this one.
  final shared = Rxn<PickedFile>();

  /// News about what is being read aloud. The run is the one given to [speak],
  /// to tell one reading from another.
  final speech =
      StreamController<({int run, SpeechNews news, int? part})>.broadcast();

  final voice = StreamController<({VoiceNews news, double level})>.broadcast();

  /// Whether a recording goes on while the app is out of sight.
  static bool get recordsInBackground =>
      defaultTargetPlatform == TargetPlatform.iOS;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<DeviceService> init() async {
    if (!supported) return this;
    _phone.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'shared':
          await _takeShared();
        case 'level' || 'cutOff' || 'played':
          voice.add((
            news: VoiceNews.values.byName(call.method),
            level: call.arguments is num ? call.arguments.toDouble() : 0,
          ));
        default:
          final news = SpeechNews.values.asNameMap()[call.method];
          final about = call.arguments;
          if (news == null || about is! Map) return;
          speech.add((run: about['run'], news: news, part: about['part']));
      }
    });
    await _takeShared();
    return this;
  }

  Future<void> _takeShared() async {
    final file = _file(await _phone.invokeMapMethod('takeShared'));
    if (file != null) shared.value = file;
  }

  PickedFile? _file(Map<String, Object?>? file) => file == null
      ? null
      : (name: file['name']! as String, bytes: file['bytes']! as Uint8List);

  /// Lets someone choose a file. Returns null if they change their mind.
  Future<PickedFile?> pickFile() async =>
      _file(await _phone.invokeMapMethod('pickFile'));

  Future<void> openLink(Uri link) async {
    if (supported) await _phone.invokeMethod<void>('openLink', '$link');
  }

  // Calendars

  /// Asks to read calendars. Returns false if the person says no.
  Future<bool> requestCalendars() async =>
      await _phone.invokeMethod<bool>('requestCalendars') ?? false;

  /// Every calendar on the phone, or null if the app may not read them.
  Future<List<PhoneCalendar>?> calendars() async {
    if (!supported) return null;
    final found = await _phone.invokeListMethod<Map<Object?, Object?>>(
      'calendars',
    );
    return found
        ?.map(
          (calendar) => (
            id: calendar['id']! as String,
            name: calendar['name']! as String,
            account: calendar['account']! as String,
          ),
        )
        .toList();
  }

  /// The events between two days, soonest first, or null if the app may not
  /// read them.
  Future<List<CalendarEvent>?> events(
    String calendar,
    DateTime from,
    DateTime to,
  ) async {
    final found = await _phone.invokeListMethod<Map<Object?, Object?>>(
      'events',
      {
        'calendar': calendar,
        'from': from.millisecondsSinceEpoch,
        'to': to.millisecondsSinceEpoch,
      },
    );
    return found?.map((event) {
      final day = event['day'] as String?;
      return (
        id: event['id']! as String,
        title: event['title']! as String,
        notes: event['notes']! as String,
        start: day != null
            ? dayOf(DateTime.parse(day))
            : DateTime.fromMillisecondsSinceEpoch(event['start']! as int),
        wholeDay: day != null,
      );
    }).toList()?..sort((a, b) => a.start.compareTo(b.start));
  }

  // Speech

  /// Reads [parts] aloud, one after the other. Returns false if the phone has
  /// no voice to do it with.
  Future<bool> speak(
    List<String> parts, {
    required int run,
    required double speed,
  }) async =>
      await _phone.invokeMethod<bool>('speak', {
        'parts': parts,
        'run': run,
        'speed': speed,
      }) ??
      false;

  Future<void> stopSpeaking() async {
    if (supported) await _phone.invokeMethod<void>('stopSpeaking');
  }

  // Voice notes

  Future<bool> requestMicrophone() async =>
      await _phone.invokeMethod<bool>('requestMicrophone') ?? false;

  Future<bool> startRecording(String file) async =>
      await _phone.invokeMethod<bool>('startRecording', file) ?? false;

  /// Ends the recording. Returns its length in seconds, or null if there is
  /// nothing worth keeping.
  Future<double?> stopRecording() =>
      _phone.invokeMethod<double>('stopRecording');

  Future<bool> playRecording(String file) async =>
      await _phone.invokeMethod<bool>('playRecording', file) ?? false;

  Future<void> stopPlaying() => _phone.invokeMethod<void>('stopPlaying');

  /// Has the phone write down what was said. Throws a [PlatformException] that
  /// says why if it can't.
  Future<String> transcribe(String file) async =>
      await _phone.invokeMethod<String>('transcribe', file) ?? '';

  /// Deletes every recording except [files].
  Future<void> keepRecordings(List<String> files) async {
    if (supported) await _phone.invokeMethod<void>('keepRecordings', files);
  }
}
