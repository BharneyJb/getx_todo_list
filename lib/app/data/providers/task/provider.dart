import 'dart:convert';

import 'package:get/get.dart';

import '../../../core/utils/keys.dart';
import '../../services/storage/models/task.dart';
import '../../services/storage/services.dart';

class TaskProvider {
  final _storage = Get.find<StorageService>();

  List<Task> readTasks() {
    final List<dynamic> saved = jsonDecode(_storage.read(taskKey).toString());
    return [for (final task in saved) Task.fromJson(task)];
  }

  void writeTasks(List<Task> tasks) {
    _storage.write(taskKey, jsonEncode(tasks));
  }
}
