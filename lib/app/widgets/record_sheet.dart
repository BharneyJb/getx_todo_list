import 'dart:async';

import 'package:get/get.dart';

import '../controllers/voice_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/device.dart';
import '../data/voice_note.dart';
import '../pages/note_page.dart';
import 'messages.dart';

/// Records a voice note for a todo, or for a new one if there is no [todoId].
Future<void> recordVoiceNote(BuildContext context, {int? todoId}) async {
  final voice = Get.find<VoiceController>();
  if (!await voice.requestMicrophone()) {
    if (context.mounted) {
      showMessage(
        context,
        'Let Pebbly use the microphone in your phone’s settings first',
      );
    }
    return;
  }
  if (!await voice.start()) {
    if (context.mounted) {
      showMessage(context, 'The microphone is busy. Try again in a moment.');
    }
    return;
  }
  if (!context.mounted) return voice.discard();
  final keep = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // A stray tap shouldn't end it.
    isDismissible: false,
    enableDrag: false,
    showDragHandle: false,
    builder: (_) => const _RecordSheet(),
  );
  if (keep == false) return voice.discard();
  final id = await voice.finish(todoId: todoId);
  if (id == null) {
    if (context.mounted) showMessage(context, 'That was too short to keep');
  } else if (todoId == null) {
    Get.to(() => NotePage(todoId: id));
  }
}

class _RecordSheet extends StatefulWidget {
  const _RecordSheet();

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _voice = Get.find<VoiceController>();
  final _watch = Stopwatch()..start();
  late final Timer _tick;
  late final Worker _cutOff;
  late final AppLifecycleListener _lifecycle;
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {});
      if (_watch.elapsed >= VoiceController.longest) _end(true);
    });
    _cutOff = ever(_voice.cutOff, (_) => _end(true));
    _lifecycle = AppLifecycleListener(
      // Android gives an app out of sight nothing but silence.
      onHide: () {
        if (!DeviceService.recordsInBackground) _end(true);
      },
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    _cutOff.dispose();
    _lifecycle.dispose();
    super.dispose();
  }

  void _end(bool keep) {
    if (_ended || !mounted) return;
    _ended = true;
    Navigator.pop(context, keep);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _end(true);
    },
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 132,
            child: Obx(
              () => Center(
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  width: 84 + 48 * _voice.level.value,
                  height: 84 + 48 * _voice.level.value,
                  decoration: BoxDecoration(
                    color: context.colors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.mic_rounded,
                    size: 36,
                    color: context.colors.onAccent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            VoiceNote.length(_watch.elapsed.inSeconds),
            style: context.text.displaySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'I’m listening. I’ll write it down when you stop.',
            textAlign: TextAlign.center,
            style: context.text.bodyLarge!.copyWith(
              color: context.colors.muted,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _end(true),
              child: const Text('Stop and save'),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => _end(false),
            child: const Text('Throw it away'),
          ),
        ],
      ),
    ),
  );
}
