import 'dart:convert';

import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

const tasksKey = 'tasks';
const profileKey = 'profile';
const activityKey = 'activity';

/// Saves the app's data on the device. Nothing leaves the phone.
class StorageService extends GetxService {
  late GetStorage _box;

  Future<StorageService> init() async {
    await GetStorage.init();
    _box = GetStorage();
    return this;
  }

  dynamic read(String key) => _box.read(key);
  void write(String key, dynamic value) => _box.write(key, value);

  /// Reads a value written by [writeJson], or null if there is none.
  dynamic readJson(String key) {
    final value = read(key);
    // The first version of the app started with a plain empty list.
    return value is String ? jsonDecode(value) : value;
  }

  void writeJson(String key, Object value) => write(key, jsonEncode(value));
}
