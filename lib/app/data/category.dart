/// The parts of life a task can belong to.
enum TaskCategory {
  work('Work and career', 0xe8f1),
  learning('Reading and learning', 7),
  fitness('Fitness and health', 6),
  spirit('Spiritual growth', 13),
  growth('Personal development', 14);

  final String label;

  /// The id of the icon that suits it.
  final int icon;
  const TaskCategory(this.label, this.icon);
}
