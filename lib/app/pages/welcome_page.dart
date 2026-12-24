import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/profile_controller.dart';
import '../controllers/task_controller.dart';
import '../core/icons.dart';
import '../core/material.dart';
import '../core/theme.dart';
import '../data/category.dart';
import '../data/todo.dart';
import '../widgets/buddy_editor.dart';
import '../widgets/choice.dart';
import '../widgets/pebble.dart';
import '../widgets/stone_stack.dart';

typedef _Starter = ({
  String title,
  int icon,
  int color,
  TaskCategory? category,
  List<String> todos,
});

/// Ready-made tasks that also show what a task and its todos look like.
const _starters = <_Starter>[
  (
    title: 'Get fit',
    icon: 6,
    color: 1,
    category: TaskCategory.fitness,
    todos: ['Pick three workout days', 'Take a 20 minute walk', 'Plan a meal'],
  ),
  (
    title: 'Save money',
    icon: 4,
    color: 2,
    category: null,
    todos: [
      'List last month’s spending',
      'Set a weekly limit',
      'Move something into savings',
    ],
  ),
  (
    title: 'Learn something new',
    icon: 2,
    color: 3,
    category: TaskCategory.learning,
    todos: ['Choose a topic', 'Find one good course', 'Study for 25 minutes'],
  ),
  (
    title: 'Start a side project',
    icon: 5,
    color: 4,
    category: TaskCategory.work,
    todos: [
      'Write the idea in one line',
      'Tell a friend',
      'Build a tiny version',
    ],
  ),
  (
    title: 'Sort out the house',
    icon: 1,
    color: 7,
    category: null,
    todos: ['Clear one drawer', 'Do the laundry', 'Fix one broken thing'],
  ),
  (
    title: 'Read more',
    icon: 7,
    color: 6,
    category: TaskCategory.learning,
    todos: ['Choose a book', 'Read ten pages', 'Leave it by the bed'],
  ),
];

/// Sets up someone's pebble, their goal and their first tasks.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final _controller = Get.find<ProfileController>();
  final _tasks = Get.find<TaskController>();
  final _name = TextEditingController();
  final _picked = <_Starter>{};
  int _step = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (_step == 0) {
      _controller.save(_controller.value.copyWith(name: _name.text.trim()));
    }
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    for (final starter in _starters.where(_picked.contains)) {
      _tasks.addTask(
        title: starter.title,
        icon: starter.icon,
        color: stoneColors[starter.color].toARGB32(),
        category: starter.category,
        todos: [
          for (final (i, title) in starter.todos.indexed)
            // One todo from each is due today, so the first day has a start.
            Todo.create(title, due: i == 0 ? _tasks.today : null),
        ],
      );
    }
    _controller.save(_controller.value.copyWith(onboarded: true));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _step--);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayFor(colors.ground),
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  children: [
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        child: SingleChildScrollView(
                          key: ValueKey(_step),
                          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                          child: SizedBox(
                            width: double.infinity,
                            child: switch (_step) {
                              0 => _nameStep(context),
                              1 => _buddyStep(context),
                              _ => _taskStep(context),
                            },
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _next,
                          child: Text(switch (_step) {
                            0 => 'Continue',
                            1 => 'That’s my pebble',
                            _ when _picked.isEmpty =>
                              'Start with a clean slate',
                            _ => 'Let’s go',
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buddy(double size, {PebbleMood mood = PebbleMood.happy}) => Obx(
    () => PebbleBuddy(
      color: stoneColors[_controller.value.stone],
      face: _controller.value.face,
      mood: mood,
      size: size,
    ),
  );

  Widget _nameStep(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 24),
      _buddy(210),
      const SizedBox(height: 36),
      Text('Hi, I’m your pebble.', style: context.text.displaySmall),
      const SizedBox(height: 10),
      Text(
        'I’ll help you finish big things one small step at a time. What should '
        'I call you?',
        style: context.text.bodyLarge!.copyWith(color: context.colors.muted),
      ),
      const SizedBox(height: 22),
      TextField(
        controller: _name,
        maxLength: 24,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _next(),
        decoration: const InputDecoration(
          hintText: 'Your name',
          counterText: '',
        ),
      ),
    ],
  );

  Widget _buddyStep(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Center(child: _buddy(170)),
      const SizedBox(height: 24),
      Text(
        _name.text.trim().isEmpty
            ? 'Make me yours'
            : 'Make me yours, ${_name.text.trim()}',
        style: context.text.displaySmall,
      ),
      const SizedBox(height: 8),
      Text(
        'My colour becomes the colour of your app.',
        style: context.text.bodyLarge!.copyWith(color: context.colors.muted),
      ),
      const SizedBox(height: 18),
      Obx(
        () => BuddyEditor(
          profile: _controller.value,
          onChanged: _controller.save,
        ),
      ),
      const SizedBox(height: 26),
      Text('How many todos make a good day?', style: context.text.titleMedium),
      const SizedBox(height: 10),
      Obx(
        () => GoalStepper(
          goal: _controller.value.dailyGoal,
          onChanged: (goal) =>
              _controller.save(_controller.value.copyWith(dailyGoal: goal)),
        ),
      ),
    ],
  );

  Widget _taskStep(BuildContext context) {
    final muted = context.text.bodyLarge!.copyWith(color: context.colors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What do you want to finish?', style: context.text.displaySmall),
        const SizedBox(height: 18),
        Row(
          children: [
            SizedBox(
              width: 104,
              height: 118,
              child: StoneStack(
                done: 3,
                total: 4,
                color: context.colors.accent,
                outline: context.colors.muted,
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: muted,
                  children: [
                    TextSpan(text: 'A task', style: context.text.titleMedium),
                    const TextSpan(
                      text: ' is the big thing: the whole stack.\n\n',
                    ),
                    TextSpan(text: 'A todo', style: context.text.titleMedium),
                    const TextSpan(
                      text: ' is one small step. Do it and a stone goes on.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Text('Pick any to start with', style: context.text.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final starter in _starters)
              Choice(
                label: starter.title,
                icon: iconFor(starter.icon),
                color: stoneColors[starter.color],
                selected: _picked.contains(starter),
                onTap: () => setState(() {
                  if (!_picked.remove(starter)) _picked.add(starter);
                }),
              ),
          ],
        ),
      ],
    );
  }
}
