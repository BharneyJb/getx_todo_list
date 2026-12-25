import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';

/// The outline of a smooth stone filling [rect]. Each [seed] gives a slightly
/// different stone.
Path stonePath(Rect rect, int seed) {
  final random = Random(seed);
  final lean = random.nextDouble() * pi * 2;
  final bump = random.nextDouble() * pi * 2;
  final path = Path();
  const steps = 144; // Enough to look round at the size of an app icon.
  for (var i = 0; i <= steps; i++) {
    final angle = i / steps * pi * 2;
    // A superellipse is fuller than an oval, like a worn stone.
    double curve(double v) => v.sign * pow(v.abs(), 0.78).toDouble();
    final wobble =
        0.96 + 0.025 * sin(2 * angle + lean) + 0.02 * sin(3 * angle + bump);
    final x = rect.center.dx + rect.width / 2 * curve(cos(angle)) * wobble;
    final y = rect.center.dy + rect.height / 2 * curve(sin(angle)) * wobble;
    i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
  }
  return path..close();
}

/// Paints a solid stone with a soft shadow side, a highlight and speckles.
void paintStone(Canvas canvas, Rect rect, Color color, int seed) {
  final path = stonePath(rect, seed);
  canvas.save();
  canvas.clipPath(path);
  canvas.drawPath(path, Paint()..color = Color.lerp(color, _shade, 0.16)!);
  canvas.drawPath(
    path.shift(Offset(-rect.width * 0.02, -rect.height * 0.09)),
    Paint()..color = color,
  );
  final random = Random(seed + 1);
  final speck = Paint()
    ..color = Color.lerp(color, _shade, 0.22)!.withValues(alpha: 0.7);
  for (var i = 0; i < 6; i++) {
    canvas.drawCircle(
      Offset(
        rect.left + rect.width * (0.12 + 0.76 * random.nextDouble()),
        rect.top + rect.height * (0.55 + 0.35 * random.nextDouble()),
      ),
      rect.shortestSide * (0.012 + 0.014 * random.nextDouble()),
      speck,
    );
  }
  canvas.drawOval(
    Rect.fromLTWH(
      rect.left + rect.width * 0.18,
      rect.top + rect.height * 0.1,
      rect.width * 0.24,
      rect.height * 0.1,
    ),
    Paint()..color = Colors.white.withValues(alpha: 0.4),
  );
  canvas.restore();
}

const _shade = Color(0xFF1B1030);

enum PebbleMood { calm, happy, sleepy }

/// Paints a face on a stone. [blink] goes from 0 (open eyes) to 1 (closed).
void paintFace(
  Canvas canvas,
  Rect rect,
  Color stone, {
  PebbleFace face = PebbleFace.bright,
  PebbleMood mood = PebbleMood.calm,
  double blink = 0,
}) {
  final color = onColor(stone);
  final unit = min(rect.width, rect.height * 1.25);
  final fill = Paint()..color = color;
  final stroke = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = unit * 0.034
    ..strokeCap = StrokeCap.round;
  final center = Offset(rect.center.dx, rect.top + rect.height * 0.46);
  final gap = unit * 0.17;
  final left = center.translate(-gap, 0), right = center.translate(gap, 0);

  for (final eye in [left, right]) {
    if (mood == PebbleMood.sleepy) {
      canvas.drawArc(
        Rect.fromCenter(center: eye, width: unit * 0.13, height: unit * 0.08),
        0,
        pi,
        false,
        stroke,
      );
      continue;
    }
    final height = unit * 0.13 * (1 - blink * 0.88);
    canvas.drawOval(
      Rect.fromCenter(center: eye, width: unit * 0.1, height: height),
      fill,
    );
    if (blink < 0.4) {
      canvas.drawCircle(
        eye.translate(unit * 0.018, -unit * 0.028),
        unit * 0.018,
        Paint()..color = stone,
      );
    }
  }

  switch (face) {
    case PebbleFace.bright:
      break;
    case PebbleFace.cool:
      final frame = Path();
      for (final eye in [left, right]) {
        frame.addRRect(
          RRect.fromRectAndCorners(
            Rect.fromCenter(
              center: eye.translate(0, unit * 0.01),
              width: unit * 0.27,
              height: unit * 0.17,
            ),
            topLeft: Radius.circular(unit * 0.03),
            topRight: Radius.circular(unit * 0.03),
            bottomLeft: Radius.circular(unit * 0.09),
            bottomRight: Radius.circular(unit * 0.09),
          ),
        );
      }
      canvas.drawPath(frame, Paint()..color = const Color(0xFF17191C));
      canvas.drawLine(
        left.translate(0, -unit * 0.055),
        right.translate(0, -unit * 0.055),
        Paint()
          ..color = const Color(0xFF17191C)
          ..strokeWidth = unit * 0.035,
      );
      for (final eye in [left, right]) {
        canvas.drawLine(
          eye.translate(-unit * 0.06, unit * 0.02),
          eye.translate(-unit * 0.02, -unit * 0.03),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.7)
            ..strokeWidth = unit * 0.02
            ..strokeCap = StrokeCap.round,
        );
      }
    case PebbleFace.freckles:
      for (final side in [-1, 1]) {
        for (final (dx, dy) in [(0.25, 0.09), (0.3, 0.12), (0.31, 0.07)]) {
          canvas.drawCircle(
            center.translate(side * unit * dx, unit * dy),
            unit * 0.012,
            fill,
          );
        }
      }
    case PebbleFace.specs:
      final frame = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * 0.024;
      canvas.drawCircle(left, unit * 0.125, frame);
      canvas.drawCircle(right, unit * 0.125, frame);
      canvas.drawLine(
        left.translate(unit * 0.125, 0),
        right.translate(-unit * 0.125, 0),
        frame,
      );
  }

  final mouth = center.translate(0, unit * 0.16);
  switch (mood) {
    case PebbleMood.calm:
      canvas.drawArc(
        Rect.fromCenter(center: mouth, width: unit * 0.16, height: unit * 0.1),
        0.15,
        pi - 0.3,
        false,
        stroke,
      );
    case PebbleMood.happy:
      canvas.drawPath(
        Path()
          ..moveTo(mouth.dx - unit * 0.1, mouth.dy)
          ..quadraticBezierTo(
            mouth.dx,
            mouth.dy + unit * 0.2,
            mouth.dx + unit * 0.1,
            mouth.dy,
          )
          ..close(),
        fill,
      );
    case PebbleMood.sleepy:
      canvas.drawOval(
        Rect.fromCenter(
          center: mouth.translate(0, unit * 0.02),
          width: unit * 0.05,
          height: unit * 0.06,
        ),
        fill,
      );
  }
}

/// Paints a whole pebble with feet. [breath] stretches it a little.
void paintBuddy(
  Canvas canvas,
  Size size,
  Color color, {
  required PebbleFace face,
  required PebbleMood mood,
  double breath = 0,
  double blink = 0,
}) {
  final feet = Paint()..color = Color.lerp(color, _shade, 0.3)!;
  for (final x in [0.36, 0.64]) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * x, size.height * 0.94),
        width: size.width * 0.16,
        height: size.height * 0.11,
      ),
      feet,
    );
  }
  final height = size.height * 0.94 * (1 + breath);
  final rect = Rect.fromLTWH(
    0,
    size.height * 0.95 - height,
    size.width,
    height,
  );
  paintStone(canvas, rect, color, 7);
  paintFace(canvas, rect, color, face: face, mood: mood, blink: blink);
}

/// A happy pebble as a PNG image, for reminders outside the app.
Future<Uint8List> pebbleImage(
  Color color,
  PebbleFace face, {
  double blink = 0,
}) async {
  const size = Size(368, 316); // Sharp at 92 dp on the densest screens.
  final recorder = ui.PictureRecorder();
  paintBuddy(
    Canvas(recorder),
    size,
    color,
    face: face,
    mood: PebbleMood.happy,
    blink: blink,
  );
  final image = await recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// Someone's own pebble. It breathes and blinks, unless the phone is set to
/// reduce motion.
class PebbleBuddy extends StatefulWidget {
  final Color color;
  final PebbleFace face;
  final PebbleMood mood;
  final double size;

  const PebbleBuddy({
    super.key,
    required this.color,
    required this.face,
    this.mood = PebbleMood.calm,
    this.size = 120,
  });

  @override
  State<PebbleBuddy> createState() => _PebbleBuddyState();
}

class _PebbleBuddyState extends State<PebbleBuddy>
    with SingleTickerProviderStateMixin {
  late final _life = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _life.stop();
    } else if (!_life.isAnimating) {
      _life.repeat();
    }
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.size, widget.size * 0.86),
          painter: _BuddyPainter(
            life: _life,
            color: widget.color,
            face: widget.face,
            mood: widget.mood,
          ),
        ),
      ),
    );
  }
}

class _BuddyPainter extends CustomPainter {
  final Animation<double> life;
  final Color color;
  final PebbleFace face;
  final PebbleMood mood;

  _BuddyPainter({
    required this.life,
    required this.color,
    required this.face,
    required this.mood,
  }) : super(repaint: life);

  @override
  void paint(Canvas canvas, Size size) {
    final breath = sin(life.value * pi * 4) * 0.012;
    final blink = max(0.0, 1 - (life.value - 0.7).abs() * 45);
    paintBuddy(
      canvas,
      size,
      color,
      face: face,
      mood: mood,
      breath: breath,
      blink: blink,
    );
  }

  @override
  bool shouldRepaint(_BuddyPainter old) =>
      old.color != color || old.face != face || old.mood != mood;
}
