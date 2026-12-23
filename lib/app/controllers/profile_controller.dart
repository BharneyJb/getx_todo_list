import 'package:get/get.dart';

import '../data/profile.dart';
import '../data/storage.dart';

class ProfileController extends GetxController {
  final _storage = Get.find<StorageService>();
  late final Rx<Profile> profile;

  Profile get value => profile.value;

  @override
  void onInit() {
    super.onInit();
    final saved = _storage.readJson(profileKey);
    profile = (saved == null ? const Profile() : Profile.fromJson(saved)).obs;
  }

  void save(Profile updated) {
    profile.value = updated;
    _storage.writeJson(profileKey, updated);
  }
}
