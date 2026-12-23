import '../core/material.dart';
import '../core/theme.dart';

/// A pill that can be picked from a group.
class Choice extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final Color? color;

  /// Set when the pill sits on a panel, where its usual fill wouldn't show.
  final bool onPanel;
  final VoidCallback onTap;

  const Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color,
    this.onPanel = false,
  });

  @override
  Widget build(BuildContext context) {
    final fill = selected
        ? (color ?? context.colors.ink)
        : onPanel
        ? context.colors.ground
        : context.colors.surface;
    final ink = selected ? onColor(fill) : context.colors.ink;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: ink),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelLarge!.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
