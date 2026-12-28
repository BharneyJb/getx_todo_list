import 'package:equatable/equatable.dart';

import '../core/material.dart';

/// How a person's pebble looks at the world.
enum PebbleFace { bright, cool, freckles, specs }

/// Which reminders ring for half a minute. The rest chime once.
enum ReminderStyle { ringAlways, ringUrgent, chime }

/// Everything that makes the app someone's own.
class Profile extends Equatable {
  final String name;

  /// An index into [stoneColors]. It sets the colour of the whole app.
  final int stone;
  final PebbleFace face;

  /// How many todos make a good day.
  final int dailyGoal;
  final ThemeMode themeMode;
  final bool onboarded;
  final ReminderStyle reminderStyle;

  /// Whether the extra reminder permissions have been explained yet.
  final bool reminderSetupSeen;

  /// When todos can be planned for, in minutes after midnight.
  final int planFrom, planTo;
  final bool planWeekends;

  /// Whether to ask about todos that aren't done yet, after their reminders
  /// and every evening at [reviewAt].
  final bool checkIns;
  final int reviewAt;

  /// Whether to send a bit of encouragement every day at [cheerAt].
  final bool cheers;
  final int cheerAt;
  final bool weeklyReport;

  /// How fast notes are read aloud, where 1 is the voice's own pace.
  final double readingSpeed;

  const Profile({
    this.name = '',
    this.stone = 0,
    this.face = PebbleFace.bright,
    this.dailyGoal = 3,
    this.themeMode = ThemeMode.system,
    this.onboarded = false,
    this.reminderStyle = ReminderStyle.ringAlways,
    this.reminderSetupSeen = false,
    this.planFrom = 9 * 60,
    this.planTo = 20 * 60,
    this.planWeekends = true,
    this.checkIns = true,
    this.reviewAt = 20 * 60,
    this.cheers = true,
    this.cheerAt = 8 * 60,
    this.weeklyReport = true,
    this.readingSpeed = 1,
  });

  Profile copyWith({
    String? name,
    int? stone,
    PebbleFace? face,
    int? dailyGoal,
    ThemeMode? themeMode,
    bool? onboarded,
    ReminderStyle? reminderStyle,
    bool? reminderSetupSeen,
    int? planFrom,
    int? planTo,
    bool? planWeekends,
    bool? checkIns,
    int? reviewAt,
    bool? cheers,
    int? cheerAt,
    bool? weeklyReport,
    double? readingSpeed,
  }) => Profile(
    name: name ?? this.name,
    stone: stone ?? this.stone,
    face: face ?? this.face,
    dailyGoal: dailyGoal ?? this.dailyGoal,
    themeMode: themeMode ?? this.themeMode,
    onboarded: onboarded ?? this.onboarded,
    reminderStyle: reminderStyle ?? this.reminderStyle,
    reminderSetupSeen: reminderSetupSeen ?? this.reminderSetupSeen,
    planFrom: planFrom ?? this.planFrom,
    planTo: planTo ?? this.planTo,
    planWeekends: planWeekends ?? this.planWeekends,
    checkIns: checkIns ?? this.checkIns,
    reviewAt: reviewAt ?? this.reviewAt,
    cheers: cheers ?? this.cheers,
    cheerAt: cheerAt ?? this.cheerAt,
    weeklyReport: weeklyReport ?? this.weeklyReport,
    readingSpeed: readingSpeed ?? this.readingSpeed,
  );

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    name: json['name'] ?? '',
    stone: json['stone'] ?? 0,
    face: PebbleFace.values.asNameMap()[json['face']] ?? PebbleFace.bright,
    dailyGoal: json['dailyGoal'] ?? 3,
    themeMode:
        ThemeMode.values.asNameMap()[json['themeMode']] ?? ThemeMode.system,
    onboarded: json['onboarded'] ?? false,
    reminderStyle:
        ReminderStyle.values.asNameMap()[json['reminderStyle']] ??
        ReminderStyle.ringAlways,
    reminderSetupSeen: json['reminderSetupSeen'] ?? false,
    planFrom: json['planFrom'] ?? 9 * 60,
    planTo: json['planTo'] ?? 20 * 60,
    planWeekends: json['planWeekends'] ?? true,
    checkIns: json['checkIns'] ?? true,
    reviewAt: json['reviewAt'] ?? 20 * 60,
    cheers: json['cheers'] ?? true,
    cheerAt: json['cheerAt'] ?? 8 * 60,
    weeklyReport: json['weeklyReport'] ?? true,
    readingSpeed: (json['readingSpeed'] ?? 1).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'stone': stone,
    'face': face.name,
    'dailyGoal': dailyGoal,
    'themeMode': themeMode.name,
    'onboarded': onboarded,
    'reminderStyle': reminderStyle.name,
    'reminderSetupSeen': reminderSetupSeen,
    'planFrom': planFrom,
    'planTo': planTo,
    'planWeekends': planWeekends,
    'checkIns': checkIns,
    'reviewAt': reviewAt,
    'cheers': cheers,
    'cheerAt': cheerAt,
    'weeklyReport': weeklyReport,
    'readingSpeed': readingSpeed,
  };

  @override
  List<Object?> get props => [
    name,
    stone,
    face,
    dailyGoal,
    themeMode,
    onboarded,
    reminderStyle,
    reminderSetupSeen,
    planFrom,
    planTo,
    planWeekends,
    checkIns,
    reviewAt,
    cheers,
    cheerAt,
    weeklyReport,
    readingSpeed,
  ];
}
