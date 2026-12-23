import '../material.dart';
import 'colors.dart';

/// An icon and colour the user can pick for a list.
class TaskIcon {
  /// The number saved with each list. It is an identifier rather than a glyph,
  /// so it must never change: lists already on people's phones refer to it.
  final int id;
  final IconData icon;
  final Color color;

  const TaskIcon({required this.id, required this.icon, required this.color});
}

const taskIcons = <TaskIcon>[
  TaskIcon(id: 0xe491, icon: Icons.person, color: purple),
  TaskIcon(id: 0xe8f1, icon: Icons.work, color: green),
  TaskIcon(id: 0xe8f2, icon: Icons.movie, color: yellow),
  TaskIcon(id: 0xe4dc, icon: Icons.pool, color: blue),
  TaskIcon(id: 0xe071, icon: Icons.airport_shuttle, color: lightBlue),
  TaskIcon(id: 0xe59c, icon: Icons.shopping_cart, color: pink),
];

/// Looks up a saved icon id.
///
/// Icons have to come from constants: building an [IconData] from a saved
/// number makes Flutter's release build fail.
IconData iconFor(int id) {
  for (final option in taskIcons) {
    if (option.id == id) return option.icon;
  }
  return Icons.list;
}
