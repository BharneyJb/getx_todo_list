import 'material.dart';

/// Icons for tasks, keyed by the number saved with each task. Numbers must
/// never change or be reused. The large ones come from the first version.
///
/// They have to be constants: Flutter can't build a release version if icons
/// are made from saved numbers.
const taskIcons = <int, IconData>{
  0xe8f1: Icons.work_rounded,
  0xe491: Icons.person_rounded,
  1: Icons.home_rounded,
  2: Icons.school_rounded,
  3: Icons.favorite_rounded,
  4: Icons.savings_rounded,
  5: Icons.rocket_launch_rounded,
  6: Icons.fitness_center_rounded,
  7: Icons.menu_book_rounded,
  8: Icons.brush_rounded,
  9: Icons.code_rounded,
  10: Icons.music_note_rounded,
  11: Icons.restaurant_rounded,
  12: Icons.celebration_rounded,
  13: Icons.self_improvement_rounded,
  14: Icons.trending_up_rounded,
  15: Icons.mic_rounded,
  0xe59c: Icons.shopping_cart_rounded,
  0xe071: Icons.airport_shuttle_rounded,
  0xe8f2: Icons.movie_rounded,
  0xe4dc: Icons.pool_rounded,
};

IconData iconFor(int id) => taskIcons[id] ?? Icons.flag_rounded;
