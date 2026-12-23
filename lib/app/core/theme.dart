import 'package:flutter/services.dart';

import 'material.dart';

/// The colours a pebble, a task or the whole app can be.
const stoneColors = <Color>[
  Color(0xFFFFB627), // Marigold
  Color(0xFFFF6B4A), // Coral
  Color(0xFF0B7A75), // Lagoon
  Color(0xFF3056F5), // Cobalt
  Color(0xFF8A3A9B), // Plum
  Color(0xFF9CCB1C), // Lime
  Color(0xFFF08FB4), // Rose
  Color(0xFF4FB3E8), // Sky
];

const stoneNames = [
  'Marigold',
  'Coral',
  'Lagoon',
  'Cobalt',
  'Plum',
  'Lime',
  'Rose',
  'Sky',
];

const _ink = Color(0xFF17191C);

/// The more readable of ink and white on top of [background].
Color onColor(Color background) =>
    background.computeLuminance() > 0.22 ? _ink : Colors.white;

/// A paler version of [color], for stones that sit on top of it.
Color paler(Color color) => Color.lerp(color, Colors.white, 0.42)!;

class PebblyColors extends ThemeExtension<PebblyColors> {
  final Color ground, surface, ink, muted, line, accent;

  const PebblyColors({
    required this.ground,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
  });

  factory PebblyColors.from(Color accent, Brightness brightness) {
    Color tint(Color base, double amount) => Color.lerp(base, accent, amount)!;
    return brightness == Brightness.light
        ? PebblyColors(
            ground: tint(const Color(0xFFF3F4F5), 0.05),
            surface: Colors.white,
            ink: _ink,
            muted: const Color(0xFF5E646B),
            line: tint(const Color(0xFFDDE0E3), 0.08),
            accent: accent,
          )
        : PebblyColors(
            ground: tint(const Color(0xFF111315), 0.03),
            surface: tint(const Color(0xFF1D2023), 0.05),
            ink: const Color(0xFFF2F3F4),
            muted: const Color(0xFFA4ABB2),
            line: tint(const Color(0xFF33383D), 0.06),
            accent: accent,
          );
  }

  Color get onAccent => onColor(accent);

  @override
  PebblyColors copyWith() => this;

  @override
  PebblyColors lerp(PebblyColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return PebblyColors(
      ground: mix(ground, other.ground),
      surface: mix(surface, other.surface),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      line: mix(line, other.line),
      accent: mix(accent, other.accent),
    );
  }
}

extension PebblyTheme on BuildContext {
  PebblyColors get colors => Theme.of(this).extension<PebblyColors>()!;
  TextTheme get text => Theme.of(this).textTheme;

  /// A task's colour, softened to sit behind text.
  Color soften(Color color) => Color.lerp(
    colors.surface,
    color,
    Theme.of(this).brightness == Brightness.light ? 0.2 : 0.22,
  )!;
}

/// Status bar icons that stay readable on top of [background].
SystemUiOverlayStyle overlayFor(Color background) =>
    (onColor(background) == Colors.white
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(statusBarColor: Colors.transparent);

ThemeData buildTheme(Color accent, Brightness brightness) {
  final colors = PebblyColors.from(accent, brightness);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: colors.onAccent,
        surface: colors.ground,
        onSurface: colors.ink,
        onSurfaceVariant: colors.muted,
        outline: colors.line,
        outlineVariant: colors.line,
      );
  TextStyle style(double size, FontWeight weight, double height) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: height,
    color: colors.ink,
    letterSpacing: size > 24 ? -0.6 : 0,
  );
  const rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(18)),
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Lexend',
    scaffoldBackgroundColor: colors.ground,
    extensions: [colors],
    textTheme: TextTheme(
      displaySmall: style(34, FontWeight.w700, 1.12),
      headlineMedium: style(26, FontWeight.w700, 1.2),
      titleLarge: style(20, FontWeight.w600, 1.25),
      titleMedium: style(16, FontWeight.w600, 1.3),
      bodyLarge: style(16, FontWeight.w400, 1.4),
      bodyMedium: style(14, FontWeight.w400, 1.4),
      labelLarge: style(15, FontWeight.w600, 1.2),
      labelMedium: style(13, FontWeight.w500, 1.3),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.ink,
      selectionHandleColor: accent,
      selectionColor: accent.withValues(alpha: 0.35),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.ground,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      hintStyle: TextStyle(color: colors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        borderSide: BorderSide(color: colors.ink, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.ink,
        foregroundColor: colors.ground,
        minimumSize: const Size(64, 56),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: 'Lexend',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.ink,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: 'Lexend',
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.ink,
      contentTextStyle: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 14,
        color: colors.ground,
      ),
      actionTextColor: colors.ground,
      shape: rounded,
    ),
    dividerTheme: DividerThemeData(color: colors.line, space: 1),
  );
}
