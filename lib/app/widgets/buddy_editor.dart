import '../core/material.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import 'choice.dart';
import 'color_picker.dart';

/// Colour and face pickers for someone's pebble.
class BuddyEditor extends StatelessWidget {
  final Profile profile;
  final ValueChanged<Profile> onChanged;
  final bool onPanel;

  const BuddyEditor({
    super.key,
    required this.profile,
    required this.onChanged,
    this.onPanel = false,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      StoneColorPicker(
        selected: stoneColors[profile.stone],
        onChanged: (i) => onChanged(profile.copyWith(stone: i)),
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (face, label) in const [
            (PebbleFace.bright, 'Bright'),
            (PebbleFace.cool, 'Cool'),
            (PebbleFace.freckles, 'Freckles'),
            (PebbleFace.specs, 'Specs'),
          ])
            Choice(
              label: label,
              onPanel: onPanel,
              selected: profile.face == face,
              onTap: () => onChanged(profile.copyWith(face: face)),
            ),
        ],
      ),
    ],
  );
}

/// Picks how many todos make a good day.
class GoalStepper extends StatelessWidget {
  static const max = 10;
  final int goal;
  final ValueChanged<int> onChanged;

  const GoalStepper({super.key, required this.goal, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.filledTonal(
        onPressed: goal > 1 ? () => onChanged(goal - 1) : null,
        tooltip: 'Fewer',
        icon: const Icon(Icons.remove_rounded),
      ),
      SizedBox(
        width: 48,
        child: Text(
          '$goal',
          textAlign: TextAlign.center,
          style: context.text.titleLarge,
        ),
      ),
      IconButton.filledTonal(
        onPressed: goal < max ? () => onChanged(goal + 1) : null,
        tooltip: 'More',
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}
