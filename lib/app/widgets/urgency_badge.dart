import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/task.dart';

/// Says how pressing a task is, in words and with a stronger look the more it
/// matters.
class UrgencyBadge extends StatelessWidget {
  final String text;
  final Urgency urgency;
  const UrgencyBadge._(this.text, this.urgency);

  /// The badge for [task], or null if there is nothing worth saying. With
  /// [onlyPressing], that includes anything that isn't urgent or late.
  static UrgencyBadge? of(
    Task task,
    DateTime today, {
    bool onlyPressing = false,
  }) {
    final urgency = task.urgencyOn(today);
    final pressing = urgency.index >= Urgency.urgent.index;
    if (urgency == Urgency.finished || (onlyPressing && !pressing)) return null;
    final deadline = task.deadline;
    if (deadline == null) {
      return pressing ? UrgencyBadge._('High priority', urgency) : null;
    }
    return UrgencyBadge._(describeDeadline(deadline, today), urgency);
  }

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = switch (urgency) {
      Urgency.late => (const Color(0xFFC92A1E), Colors.white),
      Urgency.urgent => (const Color(0xFFFFD9D2), const Color(0xFF8C1D12)),
      _ => (context.colors.ink.withValues(alpha: 0.1), context.colors.ink),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelMedium!.copyWith(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
