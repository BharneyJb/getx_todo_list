import '../core/material.dart';
import '../core/theme.dart';
import 'pebble.dart';

/// A row of stones to pick a colour from.
class StoneColorPicker extends StatelessWidget {
  final Color selected;
  final ValueChanged<int> onChanged;

  const StoneColorPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (i, color) in stoneColors.indexed)
          Semantics(
            label: stoneNames[i],
            selected: color == selected,
            button: true,
            child: InkResponse(
              onTap: () => onChanged(i),
              radius: 34,
              child: CustomPaint(
                size: const Size(64, 56),
                painter: _SwatchPainter(
                  color,
                  color == selected ? context.colors.ink : null,
                  i,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SwatchPainter extends CustomPainter {
  final Color color;
  final Color? ring;
  final int seed;
  _SwatchPainter(this.color, this.ring, this.seed);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    paintStone(canvas, rect.deflate(9), color, seed);
    if (ring != null) {
      canvas.drawPath(
        stonePath(rect.deflate(2.5), seed),
        Paint()
          ..color = ring!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.color != color || old.ring != ring;
}
