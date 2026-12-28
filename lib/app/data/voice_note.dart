import 'package:equatable/equatable.dart';

/// Something said out loud about a todo. The sound is in a file on the phone.
class VoiceNote extends Equatable {
  /// The file's name. The phone decides which folder it's in.
  final String file;
  final DateTime recordedAt;
  final int seconds;

  /// Whether its words have been added to the todo's notes.
  final bool written;

  const VoiceNote({
    required this.file,
    required this.recordedAt,
    required this.seconds,
    this.written = false,
  });

  VoiceNote get asWritten => VoiceNote(
    file: file,
    recordedAt: recordedAt,
    seconds: seconds,
    written: true,
  );

  /// Like "1:05".
  static String length(int seconds) =>
      '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

  factory VoiceNote.fromJson(Map<String, dynamic> json) => VoiceNote(
    file: json['file'],
    recordedAt: DateTime.parse(json['recordedAt']),
    seconds: json['seconds'],
    written: json['written'] ?? false,
  );

  Map<String, dynamic> toJson() => {
    'file': file,
    'recordedAt': recordedAt.toIso8601String(),
    'seconds': seconds,
    'written': written,
  };

  @override
  List<Object?> get props => [file, recordedAt, seconds, written];
}
