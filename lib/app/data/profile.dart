import 'package:equatable/equatable.dart';

import '../core/material.dart';

/// How a person's pebble looks at the world.
enum PebbleFace { bright, cool, freckles, specs }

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

  const Profile({
    this.name = '',
    this.stone = 0,
    this.face = PebbleFace.bright,
    this.dailyGoal = 3,
    this.themeMode = ThemeMode.system,
    this.onboarded = false,
  });

  Profile copyWith({
    String? name,
    int? stone,
    PebbleFace? face,
    int? dailyGoal,
    ThemeMode? themeMode,
    bool? onboarded,
  }) => Profile(
    name: name ?? this.name,
    stone: stone ?? this.stone,
    face: face ?? this.face,
    dailyGoal: dailyGoal ?? this.dailyGoal,
    themeMode: themeMode ?? this.themeMode,
    onboarded: onboarded ?? this.onboarded,
  );

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    name: json['name'] ?? '',
    stone: json['stone'] ?? 0,
    face: PebbleFace.values.asNameMap()[json['face']] ?? PebbleFace.bright,
    dailyGoal: json['dailyGoal'] ?? 3,
    themeMode:
        ThemeMode.values.asNameMap()[json['themeMode']] ?? ThemeMode.system,
    onboarded: json['onboarded'] ?? false,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'stone': stone,
    'face': face.name,
    'dailyGoal': dailyGoal,
    'themeMode': themeMode.name,
    'onboarded': onboarded,
  };

  @override
  List<Object?> get props => [
    name,
    stone,
    face,
    dailyGoal,
    themeMode,
    onboarded,
  ];
}
