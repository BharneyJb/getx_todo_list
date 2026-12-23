import 'dart:math';

import '../core/material.dart';
import '../core/theme.dart';
import 'pebble.dart';

/// A task's progress as a balanced stack: one stone per todo, set down as each
/// is done. Long tasks share stones so that the stack always fits.
class StoneStack extends StatelessWidget {
  static const maxStones = 6;

  final int done;
  final int total;
  final Color color;

  /// The outline of the stones still to come.
  final Color outline;

  const StoneStack({
    super.key,
    required this.done,
    required this.total,
    required this.color,
    required this.outline,
  });

  /// How many of [stones] to fill, never rounding up to finished or down to
  /// not started.
  static int filled(int done, int total, int stones) {
    if (done == 0 || total == 0) return 0;
    if (done >= total) return stones;
    return (done / total * stones).floor().clamp(1, max(1, stones - 1));
  }

  @override
  Widget build(BuildContext context) {
    final stones = total.clamp(1, maxStones);
    final target = filled(done, total, stones).toDouble();
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: target, end: target),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => CustomPaint(
          size: Size.infinite,
          painter: _StackPainter(
            filled: value,
            stones: stones,
            finished: total > 0 && done >= total,
            color: color,
            outline: outline,
          ),
        ),
      ),
    );
  }
}

class _StackPainter extends CustomPainter {
  final double filled;
  final int stones;
  final bool finished;
  final Color color, outline;

  _StackPainter({
    required this.filled,
    required this.stones,
    required this.finished,
    required this.color,
    required this.outline,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Stones keep the same proportions however many there are.
    final height = min(size.height / (stones + 0.2), size.width * 0.3);
    final base = min(size.width, height * 4);
    for (var i = 0; i < stones; i++) {
      final width = base * (1 - 0.6 * i / max(stones, 4));
      final sway = i == 0 ? 0.0 : sin(i * 2.4) * base * 0.045;
      final rect = Rect.fromLTWH(
        (size.width - width) / 2 + sway,
        size.height - height * (i + 1) * 0.97,
        width,
        height,
      );
      final placed = (filled - i).clamp(0.0, 1.0);
      if (placed < 1) {
        canvas.drawPath(
          stonePath(rect.deflate(1), i + 3),
          Paint()
            ..color = outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
      if (placed > 0) {
        // A stone drops into place from just above.
        final drop = rect.shift(Offset(0, -(1 - placed) * height * 1.6));
        final tone = i.isEven ? color : Color.lerp(color, Colors.white, 0.22)!;
        paintStone(canvas, drop, tone, i + 3);
        if (finished && i == stones - 1 && placed == 1) {
          paintFace(canvas, drop, tone, mood: PebbleMood.happy);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_StackPainter old) =>
      old.filled != filled ||
      old.stones != stones ||
      old.finished != finished ||
      old.color != color ||
      old.outline != outline;
}

/// The round checkbox used for todos: an empty stone that fills in.
class StoneCheck extends StatelessWidget {
  final bool checked;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const StoneCheck({
    super.key,
    required this.checked,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      label: label,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: checked ? 1 : 0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              builder: (context, value, _) => CustomPaint(
                size: const Size(28, 25),
                painter: _CheckPainter(value, color, context.colors.muted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double value;
  final Color color, outline;
  _CheckPainter(this.value, this.color, this.outline);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (value < 1) {
      canvas.drawPath(
        stonePath(rect.deflate(1), 7),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    if (value <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(value);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawPath(stonePath(rect, 7), Paint()..color = color);
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.3, size.height * 0.52)
        ..lineTo(size.width * 0.44, size.height * 0.67)
        ..lineTo(size.width * 0.7, size.height * 0.34),
      Paint()
        ..color = onColor(color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.value != value || old.color != color || old.outline != outline;
}
