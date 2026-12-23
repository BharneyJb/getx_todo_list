import 'dart:math';

import '../core/material.dart';
import '../core/theme.dart';
import 'pebble.dart';

/// Throws a handful of pebbles across the screen.
void showBurst(OverlayState overlay) {
  if (MediaQuery.disableAnimationsOf(overlay.context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Burst(onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _Burst extends StatefulWidget {
  final VoidCallback onDone;
  const _Burst({required this.onDone});

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1600),
        )
        ..addStatusListener((status) {
          if (status.isCompleted) widget.onDone();
        })
        ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _BurstPainter(_controller),
    ),
  );
}

class _BurstPainter extends CustomPainter {
  final Animation<double> time;
  _BurstPainter(this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(4);
    final t = time.value * 1.6;
    for (var i = 0; i < 34; i++) {
      final angle = -pi / 2 + (random.nextDouble() - 0.5) * 2.2;
      final speed = size.height * (0.55 + 0.6 * random.nextDouble());
      final radius = 7 + 11 * random.nextDouble();
      final x = size.width / 2 + cos(angle) * speed * t * 0.7;
      final y =
          size.height * 0.62 +
          sin(angle) * speed * t +
          size.height * 1.3 * t * t;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * (random.nextDouble() - 0.5) * 8);
      paintStone(
        canvas,
        Rect.fromCenter(
          center: Offset.zero,
          width: radius * 2.4,
          height: radius * 1.8,
        ),
        stoneColors[i % stoneColors.length],
        i,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}
