import 'dart:convert';

import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/utils/keys.dart';
import 'package:getx_todo_list/app/data/services/storage/services.dart';
import 'package:getx_todo_list/app/modules/detail/view.dart';
import 'package:getx_todo_list/app/modules/home/widgets/add_dialog.dart';
import 'package:getx_todo_list/app/modules/home/widgets/task_card.dart';
import 'package:getx_todo_list/main.dart';
import 'package:step_progress_indicator/step_progress_indicator.dart';

import 'fakes.dart';

Map<String, dynamic> list(
  String title, [
  Map<String, bool> todos = const {},
]) => {
  'title': title,
  'icon': 0xe8f1,
  'color': '#ff4caf50',
  'todos': [
    for (final todo in todos.entries) {'title': todo.key, 'done': todo.value},
  ],
};

void main() {
  late FakeStorage storage;

  Future<void> openApp(
    WidgetTester tester, [
    List<Map<String, dynamic>> saved = const [],
  ]) async {
    // The size of a Samsung S20+.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);
    storage = FakeStorage({taskKey: jsonEncode(saved)});
    Get.put<StorageService>(storage);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  /// Lets the confirmation message time out.
  Future<void> dismissToast(WidgetTester tester) async {
    await EasyLoading.dismiss(animation: false);
    await tester.pumpAndSettle();
  }

  tearDown(Get.reset);

  testWidgets('creates a list and adds a todo to it', (tester) async {
    await openApp(tester);
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Work');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await dismissToast(tester);
    expect(find.widgetWithText(TaskCard, 'Work'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Email Sam');
    await tester.tap(
      find.descendant(of: find.byType(AddDialog), matching: find.text('Work')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await dismissToast(tester);
    expect(find.byType(AddDialog), findsNothing);
    expect(find.text('1 Task'), findsOneWidget);
  });

  testWidgets('home cards show how much of the list is done', (tester) async {
    await openApp(tester, [
      list('Work', {'A': true, 'B': false, 'C': false}),
    ]);
    final bar = tester.widget<StepProgressIndicator>(
      find.descendant(
        of: find.byType(TaskCard),
        matching: find.byType(StepProgressIndicator),
      ),
    );
    expect(bar.currentStep, 1);
    expect(bar.totalSteps, 3);
  });

  testWidgets('system back leaves a list and keeps its changes', (
    tester,
  ) async {
    await openApp(tester, [
      list('Work', {'Email Sam': false}),
    ]);
    await tester.tap(find.byType(TaskCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Completed(1)'), findsOneWidget);
    expect(storage.values[taskKey], contains('"done":true'));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DetailPage), findsNothing);
  });

  testWidgets('system back closes the New Task screen', (tester) async {
    await openApp(tester, [list('Work')]);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AddDialog), findsNothing);
  });

  testWidgets('many lists and long titles fit on screen', (tester) async {
    final long = 'A very long title that goes on ' * 4;
    await openApp(tester, [
      list(long, {long: false, '$long done': true}),
      for (var i = 0; i < 12; i++) list('List $i'),
    ]);
    await tester.tap(find.byType(TaskCard).first);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    // Anything that overflows fails the test on its own.
  });

  testWidgets('report shows totals, and 0% when there are none', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.byIcon(Icons.data_usage));
    await tester.pumpAndSettle();
    expect(find.text('0 %'), findsOneWidget);

    Get.reset();
    await tester.pumpWidget(const SizedBox());
    await openApp(tester, [
      list('Work', {'A': true, 'B': false}),
    ]);
    await tester.tap(find.byIcon(Icons.data_usage));
    await tester.pumpAndSettle();
    expect(find.text('50 %'), findsOneWidget);
  });
}
