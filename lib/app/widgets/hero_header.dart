import 'package:flutter/services.dart';

import '../core/material.dart';
import '../core/theme.dart';

/// A block of colour at the top of a screen, with a bottom edge curved like
/// the side of a stone.
class HeroHeader extends StatelessWidget {
  final Color color;
  final Widget child;

  const HeroHeader({super.key, required this.color, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayFor(color),
      child: ClipPath(
        clipper: const _StoneEdge(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          color: color,
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + 16,
            20,
            44,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _StoneEdge extends CustomClipper<Path> {
  const _StoneEdge();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(0, size.height - 34)
    ..cubicTo(
      size.width * 0.22,
      size.height + 2,
      size.width * 0.62,
      size.height + 8,
      size.width,
      size.height - 22,
    )
    ..lineTo(size.width, 0)
    ..close();

  @override
  bool shouldReclip(_StoneEdge old) => false;
}
