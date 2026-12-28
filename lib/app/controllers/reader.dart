import 'dart:async';

import 'package:get/get.dart';

import '../data/device.dart';

/// Reads notes aloud, and knows which part it has got to.
class Reader extends GetxController {
  final _device = Get.find<DeviceService>();
  late final StreamSubscription<void> _listener;

  bool get supported => _device.supported;

  /// The part being read, or null while it's quiet.
  final part = RxnInt();

  /// Where to carry on after a pause.
  int _next = 0;

  /// Where the current reading began.
  int _offset = 0;

  /// Goes up with every reading, so that news about an old one is ignored.
  int _run = 0;

  @override
  void onInit() {
    super.onInit();
    _listener = _device.speech.stream.listen((update) {
      if (update.run != _run) return;
      switch (update.news) {
        case SpeechNews.speaking:
          part.value = _next = _offset + update.part!;
        case SpeechNews.spoken:
          part.value = null;
          _next = 0;
        case SpeechNews.stopped:
          part.value = null;
      }
    });
  }

  @override
  void onClose() {
    _listener.cancel();
    super.onClose();
  }

  /// Reads [parts], from where it was paused. Returns false if it can't.
  Future<bool> play(List<String> parts, {double speed = 1}) async {
    _offset = _next < parts.length ? _next : 0;
    final run = ++_run;
    part.value = _offset;
    final reading = await _device.speak(
      parts.sublist(_offset),
      run: run,
      speed: speed,
    );
    if (!reading && run == _run) part.value = null;
    return reading;
  }

  void pause() {
    _run++;
    part.value = null;
    _device.stopSpeaking();
  }

  /// Stops for good, so that the next reading starts from the beginning.
  void stop() {
    if (part.value != null) pause();
    _next = 0;
  }
}
