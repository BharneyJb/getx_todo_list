import 'package:intl/intl.dart';

import '../core/dates.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/repeat.dart';
import 'choice.dart';

/// Picks how often a todo comes back, starting from [day].
class RepeatPicker extends StatelessWidget {
  final Repeat? repeat;
  final DateTime day;
  final ValueChanged<Repeat?> onChanged;

  const RepeatPicker({
    super.key,
    required this.repeat,
    required this.day,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final repeat = this.repeat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, unit, start) in [
              ('Never', null, null),
              ('Daily', RepeatUnit.day, const Repeat.daily()),
              ('Weekly', RepeatUnit.week, Repeat.weekly([day.weekday])),
              ('Monthly', RepeatUnit.month, Repeat.monthly(day.day)),
            ])
              Choice(
                label: label,
                selected: repeat?.unit == unit,
                onTap: () {
                  if (repeat?.unit != unit) onChanged(start);
                },
              ),
          ],
        ),
        if (repeat != null) ...[
          if (repeat.unit == RepeatUnit.week) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var weekday = 1; weekday <= 7; weekday++)
                  _Day(
                    weekday: weekday,
                    selected: repeat.weekdays.contains(weekday),
                    onTap: () => _toggle(repeat, weekday),
                  ),
              ],
            ),
          ],
          if (repeat.unit == RepeatUnit.month) ...[
            const SizedBox(height: 14),
            Text(
              'On the same day as the date above.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.muted,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  repeat.every == 1
                      ? 'Every ${repeat.unit.name}'
                      : 'Every ${count(repeat.every, repeat.unit.name)}',
                  style: context.text.bodyLarge,
                ),
              ),
              IconButton(
                onPressed: repeat.every == 1
                    ? null
                    : () => onChanged(repeat.withEvery(repeat.every - 1)),
                tooltip: 'More often',
                icon: const Icon(Icons.remove_rounded),
              ),
              IconButton(
                onPressed: repeat.every == 12
                    ? null
                    : () => onChanged(repeat.withEvery(repeat.every + 1)),
                tooltip: 'Less often',
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _toggle(Repeat repeat, int weekday) {
    final days = {...repeat.weekdays};
    // At least one day has to stay.
    if (!days.remove(weekday)) days.add(weekday);
    if (days.isNotEmpty) onChanged(Repeat.weekly(days, every: repeat.every));
  }
}

class _Day extends StatelessWidget {
  final int weekday;
  final bool selected;
  final VoidCallback onTap;
  const _Day({
    required this.weekday,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = DateTime(2024, 1, weekday);
    final fill = selected ? context.colors.ink : context.colors.surface;
    return Semantics(
      label: DateFormat.EEEE().format(name),
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  DateFormat.E().format(name),
                  style: context.text.labelMedium!.copyWith(
                    color: onColor(fill),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
