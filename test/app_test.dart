import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/controllers/profile_controller.dart';
import 'package:getx_todo_list/app/controllers/task_controller.dart';
import 'package:getx_todo_list/app/core/dates.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/theme.dart';
import 'package:getx_todo_list/app/data/category.dart';
import 'package:getx_todo_list/app/data/device.dart';
import 'package:getx_todo_list/app/data/profile.dart';
import 'package:getx_todo_list/app/data/reminders.dart';
import 'package:getx_todo_list/app/data/repeat.dart';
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
  late FakeDevice device;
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
    device = FakeDevice();
    storage.writeJson(
      profileKey,
      const Profile(name: 'Ada', onboarded: true, dailyGoal: 2),
    );
    tasks = launch(storage, reminders: reminders, device: device);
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
    await tester.tap(find.byType(FloatingActionButton).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Call Mum');
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('9:00'), findsOneWidget);
    // Another can be added, and starts a few hours later.
    await tester.tap(find.text('Add another time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12:00'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add todo'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TodoRow, 'Call Mum'), findsOneWidget);
    expect(reminders.scheduled, hasLength(1));
  });

  testWidgets('says so when notifications are refused', (tester) async {
    addTask('Family');
    reminders.allowed = false;
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton).last);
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
    await tester.tap(find.byType(FloatingActionButton).last);
    await tester.pumpAndSettle();
    for (final (label, times) in [
      ('Remind me', findsOneWidget),
      ('Add another time', findsNothing),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Make reminders hard to miss'), times);
      if (times == findsOneWidget) await tester.tap(find.text('All set'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('offers an iPhone only what it has', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTask('Family');
    reminders.fullAccess = false;
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Stay until you answer'), findsOneWidget);
    expect(find.text('Fill the screen when locked'), findsNothing);
    expect(find.textContaining('Android'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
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
      final todo = tasks.itemById(todoId)!.todo;
      expect(todo.snoozedTo, DateTime(2026, 12, 23, 10, 10));
      expect(reminders.scheduled.keys, contains(todoId));
    });

    testWidgets('stops when dismissed with back', (tester) async {
      await remind(tester, ReminderAction.open);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPage), findsNothing);
      expect(reminders.silenced, [todoId]);
      expect(reminders.scheduled.keys, contains(todoId));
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

  testWidgets('a todo can repeat on chosen days', (tester) async {
    addTask('Family');
    await openApp(tester);
    await tester.tap(find.byType(FloatingActionButton).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Call Mum');
    await tester.scrollUntilVisible(
      find.text('Weekly'),
      200,
      scrollable: find.byType(Scrollable).hitTestable().last,
    );
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Less often'));
    await tester.pumpAndSettle();
    // Today is a Wednesday, so that day is already picked.
    await tester.tap(find.text('Fri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wed'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add todo'));
    await tester.pumpAndSettle();
    final todo = tasks.tasks.single.todos.single;
    expect(todo.repeat, Repeat.weekly([5]));
    expect(todo.due, DateTime(2026, 12, 25));
    expect(find.text('Every Friday'), findsOneWidget);
  });

  testWidgets('a check-in can move a todo to tomorrow', (tester) async {
    final todo = Todo.create('Call Mum', due: testToday, remindAt: 540);
    addTask('Family', [todo]);
    await openApp(tester);
    reminders.events.value = (todoId: todo.id, action: ReminderAction.tomorrow);
    await tester.pumpAndSettle();
    expect(tasks.itemById(todo.id)!.todo.due, addDays(testToday, 1));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tasks.itemById(todo.id)!.todo.due, testToday);
  });

  testWidgets('missed todos can be caught up on, one by one', (tester) async {
    final yesterday = addDays(testToday, -1);
    addTask('Family', [
      for (final title in ['Done', 'Moved', 'Dropped', 'Last'])
        Todo.create('$title one', due: yesterday),
    ]);
    await openApp(tester);
    await tester.tap(find.text('Catch up'));
    await tester.pumpAndSettle();

    Future<void> answer(String choice) async {
      await tester.tap(find.text(choice).hitTestable().first);
      await tester.pumpAndSettle();
    }

    final sheet = find.byType(BottomSheet);
    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Done')).first,
    );
    await tester.pumpAndSettle();
    await answer('Tomorrow');
    await answer('Delete');
    await answer('Move it to tomorrow');
    expect(sheet, findsNothing);
    final todos = {
      for (final todo in tasks.tasks.single.todos) todo.title: todo,
    };
    expect(todos['Done one']!.done, isTrue);
    expect(todos['Moved one']!.due, addDays(testToday, 1));
    expect(todos['Last one']!.due, addDays(testToday, 1));
    expect(todos, isNot(contains('Dropped one')));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tasks.tasks.single.todos, hasLength(4));
  });

  testWidgets('finishing a task while catching up closes the sheet first', (
    tester,
  ) async {
    addTask('Family', [Todo.create('Call Mum', due: addDays(testToday, -1))]);
    await openApp(tester);
    await tester.tap(find.text('Catch up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Family is done'), findsOneWidget);
  });

  testWidgets('messages open the page they are about', (tester) async {
    addTask('Family', [Todo.create('Call Mum', due: testToday)]);
    await openApp(tester);
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TaskCard));
    await tester.pumpAndSettle();
    reminders.events.value = (
      todoId: ReminderService.reportId,
      action: ReminderAction.open,
    );
    await tester.pumpAndSettle();
    expect(find.text('This week').hitTestable(), findsOneWidget);
    reminders.events.value = (
      todoId: ReminderService.reviewId,
      action: ReminderAction.open,
    );
    await tester.pumpAndSettle();
    expect(find.text('Let’s catch up'), findsOneWidget);
  });

  testWidgets('tasks can be shown by category', (tester) async {
    tasks
      ..addTask(
        title: 'Get fit',
        icon: 6,
        color: 0xFF0B7A75,
        category: TaskCategory.fitness,
      )
      ..addTask(
        title: 'Pray more',
        icon: 13,
        color: 0xFF0B7A75,
        category: TaskCategory.spirit,
      );
    await openApp(tester);
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fitness and health'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskCard), findsOneWidget);
    expect(find.text('Get fit'), findsOneWidget);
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
    for (final choice in ['Work and career', 'High', 'Pick for me']) {
      await tester.ensureVisible(find.text(choice));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Create task'));
    await tester.pumpAndSettle();
    final task = tasks.tasks.single;
    expect(task.priority, TaskPriority.urgent);
    expect(task.category, TaskCategory.work);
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
    await tester.ensureVisible(find.text('Erase everything'));
    await tester.pumpAndSettle();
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
            category: TaskCategory.learning,
            todos: [
              Todo.create(long, due: testToday, remindAt: 700),
              Todo.create(long),
              Todo.create('Missed $long', due: addDays(testToday, -1)),
              Todo.create(
                'Habit $long',
                due: testToday,
                times: [540, 720, 900, 1080, 1200],
                repeat: Repeat.weekly([1, 2, 4, 6], every: 2),
              ),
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
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final page = find.byType(Scrollable).hitTestable();
      await tester.scrollUntilVisible(
        find.text('Catch up').hitTestable(),
        200,
        scrollable: page.first,
      );
      await tester.tap(find.text('Catch up'));
      await tester.pumpAndSettle();
      expect(find.text('Let’s catch up'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      await tester.drag(page.first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.drag(page.first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      await tester.drag(page.first, const Offset(0, 9000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('This month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.drag(page.first, const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton).last);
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

  group('Notes', () {
    const notes =
        '**Note to self**\nDNS finds addresses.\n\n'
        '- See https://example.com/dns';

    Future<void> openNotes(WidgetTester tester) async {
      tasks.addTask(
        title: 'Cyber class',
        icon: 7,
        color: stoneColors[1].toARGB32(),
        todos: [Todo.create('Read memo 1', notes: notes, due: testToday)],
      );
      await openApp(tester);
      await tester.tap(find.text('Read memo 1'));
      await tester.pumpAndSettle();
    }

    testWidgets('open from a todo, with links', (tester) async {
      await openNotes(tester);
      expect(find.text('Note to self'), findsOneWidget);
      final line = find.textContaining('example.com');
      await tester.tapAt(tester.getTopLeft(line) + const Offset(20, 10));
      expect(device.opened, isEmpty); // On the words before it.
      await tester.tapAt(tester.getTopLeft(line) + const Offset(80, 10));
      expect(device.opened, [Uri.parse('https://example.com/dns')]);
    });

    testWidgets('are read aloud, and carry on after a pause', (tester) async {
      await openNotes(tester);
      await tester.tap(find.byTooltip('Listen'));
      await tester.pumpAndSettle();
      expect(device.reading, [
        'Read memo 1',
        'Note to self',
        'DNS finds addresses.',
        'See link to example.com',
      ]);
      device.speech.add((run: device.run, news: SpeechNews.speaking, part: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pumpAndSettle();
      expect(device.reading, isNull);
      await tester.tap(find.byTooltip('Listen'));
      await tester.pumpAndSettle();
      expect(device.reading!.first, 'DNS finds addresses.');

      await tester.tap(find.text('1×'));
      await tester.pumpAndSettle();
      expect(find.text('1.25×'), findsOneWidget);
      device.speech.add((run: device.run, news: SpeechNews.spoken, part: null));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Listen'));
      await tester.pumpAndSettle();
      expect(device.reading!.first, 'Read memo 1');

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(tasks.doneOn(testToday), 1);
      expect(device.reading, isNull);
    });

    testWidgets('are a tap away from a reminder', (tester) async {
      await openNotes(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final id = tasks.tasks.single.todos.single.id;
      reminders.events.value = (todoId: id, action: ReminderAction.open);
      await tester.pumpAndSettle();
      expect(find.text('DNS finds addresses.'), findsNothing);
      await tester.tap(find.text('Read the notes'));
      await tester.pumpAndSettle();
      expect(find.text('DNS finds addresses.'), findsOneWidget);
      expect(find.byType(ReminderPage), findsNothing);
      expect(reminders.silenced, [id]);
    });

    testWidgets('can be written, and the page closes when they are deleted', (
      tester,
    ) async {
      await openNotes(tester);
      await tester.tap(find.byTooltip('Edit todo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), 'New notes');
      await tester.tap(find.text('Save todo'));
      await tester.pumpAndSettle();
      expect(find.text('New notes'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit todo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete todo'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit todo'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Importing', () {
    Future<void> openImport(WidgetTester tester) async {
      await openApp(tester);
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
    }

    testWidgets('a pasted plan adds a task, which can be undone', (
      tester,
    ) async {
      await openImport(tester);
      await tester.tap(find.text('Paste a plan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '# Cyber class\n24 Dec 9am Memo 1\n  Hello\n1 Dec Old memo\n25 Dec Rest',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find the todos'));
      await tester.pumpAndSettle();
      expect(find.text('3 todos found'), findsOneWidget);
      expect(find.text('2 chosen'), findsOneWidget);
      await tester.tap(find.text('Add 2 todos'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskPage), findsOneWidget);
      final task = tasks.tasks.single;
      expect(task.title, 'Cyber class');
      expect(
        [
          for (final todo in task.todos)
            (todo.title, todo.notes, todo.remindAt),
        ],
        [('Memo 1', 'Hello', 540), ('Rest', '', 540)],
      );
      expect(reminders.scheduled, hasLength(2));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tasks.tasks, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a file twice only adds what is new', (tester) async {
      device.file = (name: 'My_plan.txt', bytes: utf8.encode('Milk\nEggs'));
      await openImport(tester);
      await tester.tap(find.text('Choose a file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 2 todos'));
      await tester.pumpAndSettle();
      expect(tasks.tasks.single.title, 'My plan');
      await tester.pageBack();
      await tester.pumpAndSettle();
      device.file = (
        name: 'My_plan.txt',
        bytes: utf8.encode('Milk\nEggs\nTea'),
      );
      await tester.tap(find.text('Choose a file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 1 todo'));
      await tester.pumpAndSettle();
      expect(tasks.tasks.single.todos.last.title, 'Tea');
      expect(tasks.tasks.single.todos, hasLength(3));
    });

    testWidgets('a file from another app opens the choices', (tester) async {
      await openApp(tester);
      device.shared.value = (name: 'a.txt', bytes: utf8.encode('Milk'));
      await tester.pumpAndSettle();
      expect(find.text('1 todo found'), findsOneWidget);
    });

    testWidgets('a file it can’t read says so', (tester) async {
      device.file = (name: 'a.pdf', bytes: utf8.encode('%PDF-1.7'));
      await openImport(tester);
      await tester.tap(find.text('Choose a file'));
      await tester.pumpAndSettle();
      expect(find.textContaining('I can only read'), findsOneWidget);
    });

    testWidgets('a calendar can be linked and unlinked', (tester) async {
      device.inCalendar['Ada’s calendar'] = [
        for (final (i, title) in ['Memo 1', 'Dentist'].indexed)
          (
            id: '$i',
            title: title,
            notes: '',
            start: DateTime(2026, 12, 24, 9 + i),
            wholeDay: false,
          ),
      ];
      await openImport(tester);
      await tester.tap(find.text('Link a calendar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ada’s calendar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 events in the next'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'memo');
      await tester.pumpAndSettle();
      expect(find.textContaining('1 event in the next'), findsOneWidget);
      await tester.tap(find.text('Link it'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskPage), findsOneWidget);
      expect(tasks.tasks.single.todos.single.title, 'Memo 1');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.textContaining('only “memo”'), findsOneWidget);
      await tester.tap(find.byTooltip('Unlink Ada’s calendar'));
      await tester.pumpAndSettle();
      expect(find.text('Linked calendars'), findsNothing);
    });

    testWidgets('screens fit large text', (tester) async {
      await openApp(tester, textScale: 2);
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste a plan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '24 Dec 9am A long name for a todo that goes on\n  Some notes',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find the todos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 1 todo'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('A long name'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('A long name'));
      await tester.pumpAndSettle();
      expect(find.text('Some notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Voice notes', () {
    testWidgets('from Today become todos named after what was said', (
      tester,
    ) async {
      device.words = 'Ask about firewalls. They came up twice.';
      await openApp(tester);
      await tester.tap(find.byTooltip('Record a voice note'));
      await tester.pumpAndSettle();
      expect(device.recording, isNotNull);
      await tester.tap(find.text('Stop and save'));
      await tester.pumpAndSettle();
      expect(device.recording, isNull);
      final task = tasks.tasks.single;
      final todo = task.todos.single;
      expect(task.title, 'Voice notes');
      expect(todo.title, 'Ask about firewalls');
      expect(todo.notes, device.words);
      expect(todo.voiceNotes.single.written, isTrue);
      expect(find.text('Voice note, 1:05'), findsOneWidget);
      expect(Todo.fromJson(jsonDecode(jsonEncode(todo))), todo);

      await tester.tap(find.byTooltip('Play voice note'));
      await tester.pumpAndSettle();
      expect(device.playing, todo.voiceNotes.single.file);
      device.voice.add((news: VoiceNews.played, level: 0));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play voice note'), findsOneWidget);
    });

    testWidgets('can be tried again, deleted and brought back', (tester) async {
      device.problem = 'network';
      final task = tasks.addTask(
        title: 'Class',
        icon: 7,
        color: stoneColors[1].toARGB32(),
        todos: [Todo.create('Read', due: testToday)],
      );
      Todo todo() => tasks.taskById(task.id)!.todos.single;
      await openApp(tester);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), 'Page 4');
      await tester.tap(find.text('Add a voice note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop and save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('needs the internet'), findsOneWidget);
      expect(todo().notes, 'Page 4');

      device
        ..problem = null
        ..words = 'And page 5';
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect((todo().title, todo().notes), ('Read', 'Page 4\n\nAnd page 5'));

      await tester.tap(find.byTooltip('Delete voice note'));
      await tester.pumpAndSettle();
      expect(todo().voiceNotes, isEmpty);
      expect(device.kept, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(todo().voiceNotes, hasLength(1));

      tasks = launch(storage, device: device);
      expect(device.kept, [todo().voiceNotes.single.file]);
    });

    testWidgets('can be thrown away, or ended by the phone', (tester) async {
      await openApp(tester, textScale: 2);
      await tester.tap(find.byTooltip('Record a voice note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Throw it away'));
      await tester.pumpAndSettle();
      expect(tasks.tasks, isEmpty);

      await tester.tap(find.byTooltip('Record a voice note'));
      await tester.pumpAndSettle();
      device.voice.add((news: VoiceNews.cutOff, level: 0));
      await tester.pumpAndSettle();
      expect(tasks.tasks.single.todos.single.title, startsWith('Voice note, '));
      expect(find.textContaining('didn’t hear any words'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('need the microphone', (tester) async {
      device.microphoneAllowed = false;
      await openApp(tester);
      await tester.tap(find.byTooltip('Record a voice note'));
      await tester.pumpAndSettle();
      expect(find.textContaining('use the microphone'), findsOneWidget);
    });
  });
}
