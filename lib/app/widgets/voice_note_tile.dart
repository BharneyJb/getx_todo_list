import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/voice_controller.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/voice_note.dart';

/// A recording on a todo, to play again or have written down.
class VoiceNoteTile extends StatelessWidget {
  final int todoId;
  final VoiceNote note;
  final VoidCallback onDelete;
  const VoiceNoteTile({
    super.key,
    required this.todoId,
    required this.note,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final voice = Get.find<VoiceController>();
    final muted = context.text.labelMedium!.copyWith(
      color: context.colors.muted,
    );
    return Obx(() {
      final playing = voice.playing.value == note.file;
      final writing = voice.writing.contains(note.file);
      final problem = voice.problems[note.file];
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
            child: Row(
              children: [
                IconButton(
                  onPressed: () =>
                      playing ? voice.stopPlaying() : voice.play(note),
                  tooltip: playing ? 'Stop playing' : 'Play voice note',
                  icon: Icon(
                    playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Voice note, ${VoiceNote.length(note.seconds)}',
                        style: context.text.bodyLarge,
                      ),
                      Text(
                        writing
                            ? 'Writing it down…'
                            : problem ??
                                  DateFormat('d MMM')
                                      .add_jm()
                                      .format(note.recordedAt),
                        style: muted,
                      ),
                      if (!note.written && !writing)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                          ),
                          onPressed: () => voice.write(todoId, note),
                          child: Text(
                            problem == null ? 'Write it down' : 'Try again',
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDelete,
                  tooltip: 'Delete voice note',
                  color: context.colors.muted,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
