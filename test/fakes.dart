import 'package:getx_todo_list/app/data/services/storage/services.dart';

/// Keeps everything in memory, so tests don't touch the disk.
class FakeStorage extends StorageService {
  final Map<String, dynamic> values;
  FakeStorage([Map<String, dynamic>? values]) : values = {...?values};

  @override
  T read<T>(String key) => values[key] as T;

  @override
  void write(String key, dynamic value) => values[key] = value;
}
