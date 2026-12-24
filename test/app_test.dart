import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/profile_controller.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
import 'package:getx_todo_list/app/core/dates.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/theme.dart';
import 'package:getx_todo_list/app/data/profile.dart';
import 'package:getx_todo_list/app/data/reminders.dart';
import 'package:getx_todo_list/app/data/storage.dart';
import 'package:getx_todo_list/app/data/task.dart';
import 'package:getx_todo_list/app/data/todo.dart';
import 'package:getx_todo_list/app/pages/reminder_page.dart';
import 'package:getx_todo_list/app/pages/task_page.dart';
import 'package:getx_todo_list/app/pages/tasks_page.dart';
import 'package:getx_todo_list/app/pages/welcome_page.dart';
import 'package:getx_todo_list/app/widgets/stone_stack.dart';
import 'package:getx_todo_list/app/widgets/todo_row.dart';
import 'package:getx_todo_list/main.dart';

import 'support.dart';

void main() {
  late FakeStorage storage;
  late FakeReminders reminders;
  late TaskController tasks;

  setUpAll(() async {
    // The real font, so that layouts are tested at their real size.
    final loader = FontLoader('Lexend');
    for (final weight in [
      '400Regular',
      '500Medium',
      '600SemiBold',
      '700Bold',
    ]) {
      loader.addFont(rootBundle.load('assets/fonts/Lexend-$weight.ttf'));
    }
    await loader.load();
  });

  setUp(() {
    storage = FakeStorage();
    reminders = FakeReminders();
    storage.writeJson(
      profileKey,
      const Profile(name: 'Ada', onboarded: true, dailyGoal: 2),
    );
    tasks = launch(storage, reminders: reminders);
  });

  tearDown(Get.reset);

  Future<void> openApp(
    WidgetTester tester, {
    Size size = const Size(384, 854), // A Samsung S20+.
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    // Also stops the pebble breathing, which would never settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const PebblyApp());
    await tester.pumpAndSettle();
  }

  /// Taps the first todo's stone and waits for the todo to move.
  Future<void> tick(WidgetTester tester) async {
    await tester.tap(find.byType(StoneCheck).first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  int addTask(String title, [List<Todo> todos = const []]) =>
      tasks.addTask(title: title, icon: 1, color: 0xFF0B7A75, todos: todos).id;

  testWidgets('a new person sets up their pebble and first task', (
    tester,
  ) async {
    storage.values.clear();
    tasks = launch(storage);
    await openApp(tester);
    await tester.enterText(find.byType(TextField), 'Dunsin');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Cobalt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Specs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('That’s my pebble'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get fit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Let’s go'));
    await tester.pumpAndSettle();

    expect(find.text('Morning, Dunsin'), findsOneWidget);
    expect(find.text('Pick three workout days'), findsOneWidget);
    expect(launch(storage).tasks.single.title, 'Get fit');
    final saved = Get.find<ProfileController>().value;
    expect(saved.face, PebbleFace.specs);
    expect(stoneNames[saved.stone], 'Cobalt');
  });

  testWidgets('creates a task, adds todos to it and finishes it', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Create a task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Move house');
    await tester.tap(find.widgetWithText(FilledButton, 'Create task'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskPage), findsOneWidget);

    for (final title in ['Book a van', 'Pack']) {
      await tester.enterText(find.byType(TextField), title);
      await tester.tap(find.byTooltip('Add todo'));
      await tester.pumpAndSettle();
    }
    expect(find.text('2 todos to go'), findsOneWidget);

    await tick(tester);
    expect(find.text('1 todo to go'), findsOneWidget);
    await tick(tester);
    expect(find.text('Move house is done'), findsOneWidget);
    await tester.tap(find.text('Nice'));
    await tester.pumpAndSettle();
    expect(find.text('Finished'), findsOneWidget);
  });

  testWidgets('adds a todo with a reminder from Today', (tester) async {
    addTask('Family');
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Call Mum');
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Remind me at 9:00'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add todo'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TodoRow, 'Call Mum'), findsOneWidget);
    expect(reminders.scheduled, hasLength(1));
  });

  testWidgets('says so when notifications are refused', (tester) async {
    addTask('Family');
    reminders.allowed = false;
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Reminders need notifications'), findsOneWidget);
    expect(find.text('Remind me'), findsOneWidget);
  });

  testWidgets('offers to make reminders stronger, but only once', (
    tester,
  ) async {
    addTask('Family');
    reminders.fullAccess = false;
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    for (final times in [findsOneWidget, findsNothing]) {
      await tester.tap(find.textContaining('Remind me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Make reminders hard to miss'), times);
      if (times == findsOneWidget) await tester.tap(find.text('All set'));
      await tester.pumpAndSettle();
    }
  });

  group('a reminder', () {
    late int todoId;

    Future<void> remind(WidgetTester tester, ReminderAction action) async {
      final todo = Todo.create('Call Mum', due: testToday, remindAt: 601);
      todoId = todo.id;
      addTask('Family', [todo, Todo.create('Write to Dad')]);
      await openApp(tester);
      reminders.events.value = (todoId: todoId, action: action);
      await tester.pumpAndSettle();
    }

    testWidgets('opens a screen where it can be done', (tester) async {
      await remind(tester, ReminderAction.open);
      expect(find.byType(ReminderPage), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPage), findsNothing);
      expect(tasks.itemById(todoId)!.todo.done, isTrue);
    });

    testWidgets('can be snoozed, and will ring again', (tester) async {
      await remind(tester, ReminderAction.open);
      await tester.tap(find.text('Snooze 10 min'));
      await tester.pumpAndSettle();
      expect(tasks.itemById(todoId)!.todo.remindAt, 610);
      expect(reminders.scheduled.keys, contains(todoId));
    });

    testWidgets('stops when dismissed with back', (tester) async {
      await remind(tester, ReminderAction.open);
      reminders.scheduled[todoId] = true;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPage), findsNothing);
      expect(reminders.scheduled, isEmpty);
      expect(tasks.itemById(todoId)!.todo.done, isFalse);
    });

    testWidgets('can be answered from the notification', (tester) async {
      await remind(tester, ReminderAction.done);
      expect(find.byType(ReminderPage), findsNothing);
      expect(tasks.itemById(todoId)!.todo.done, isTrue);
    });

    testWidgets('opens by itself while the app is in use', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTask('Family', [
        Todo.create('Call Mum', due: testToday, remindAt: 601),
      ]);
      await openApp(tester);
      expect(find.byType(ReminderPage), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('plans todos from Today, and undo takes it back', (tester) async {
    addTask('Family', [Todo.create('Call Mum'), Todo.create('Write to Dad')]);
    await openApp(tester);
    await tester.tap(find.text('Plan it for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is StoneCheck && widget.label == 'Include Call Mum',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan 1 todo'));
    await tester.pumpAndSettle();
    expect(tasks.unplannedCount, 1);
    expect(reminders.scheduled, hasLength(1));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tasks.unplannedCount, 2);
  });

  testWidgets('a task can be given a deadline and made urgent', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Create a task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tax return');
    await tester.ensureVisible(find.text('Urgent'));
    await tester.tap(find.text('Urgent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();
    final task = tasks.tasks.single;
    expect(task.priority, TaskPriority.urgent);
    expect(task.deadline!.isAfter(testToday), isTrue);
    expect(find.textContaining('Due in'), findsOneWidget);
  });

  testWidgets('swiping a todo deletes it, and undo restores it', (
    tester,
  ) async {
    addTask('Family', [Todo.create('Call Mum', due: testToday)]);
    await openApp(tester);
    await tester.drag(find.text('Call Mum'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Call Mum'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Call Mum'), findsOneWidget);
  });

  testWidgets('deleting a task goes back, and undo restores it', (
    tester,
  ) async {
    addTask('Family');
    await openApp(tester);
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TaskCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete task'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskCard), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskCard), findsOneWidget);
  });

  testWidgets('back goes to Today before leaving the app', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Morning, Ada'), findsOneWidget);
  });

  testWidgets('erasing everything returns to the welcome screens', (
    tester,
  ) async {
    addTask('Family');
    await openApp(tester);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Erase everything'),
      300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.tap(find.text('Erase everything'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erase'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);
    expect(launch(storage).tasks, isEmpty);
  });

  // Anything that overflows fails these on its own.
  for (final (name, size, scale) in [
    ('a small phone with large text', const Size(320, 568), 1.6),
    ('a tablet on its side', const Size(1280, 800), 1.0),
  ]) {
    testWidgets('every screen fits $name', (tester) async {
      final long = 'A very long title that keeps going on ' * 3;
      final id = tasks
          .addTask(
            title: long,
            icon: 1,
            color: 0xFF0B7A75,
            deadline: addDays(testToday, 1),
            todos: [
              Todo.create(long, due: testToday, remindAt: 700),
              Todo.create(long),
              for (var i = 0; i < 9; i++) Todo.create('$i').completed(testNow),
            ],
          )
          .todos
          .first
          .id;
      for (var i = 0; i < 9; i++) {
        addTask('Task $i');
      }
      await openApp(tester, size: size, textScale: scale);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TaskCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(TaskPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Pick times'),
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Pick times'));
      await tester.pumpAndSettle();
      expect(find.text('Here’s a plan'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      reminders.events.value = (todoId: id, action: ReminderAction.open);
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPage), findsOneWidget);
    });
  }
}
