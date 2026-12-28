import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'app/controllers/calendar_controller.dart';
import 'app/controllers/profile_controller.dart';
import 'app/controllers/reader.dart';
import 'app/controllers/task_controller.dart';
import 'app/controllers/voice_controller.dart';
import 'app/core/material.dart';
import 'app/core/theme.dart';
import 'app/data/device.dart';
import 'app/data/reminders.dart';
import 'app/data/storage.dart';
import 'app/pages/shell.dart';
import 'app/pages/welcome_page.dart';

const appName = 'Pebbly';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Lexend',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await Get.putAsync(() => StorageService().init());
  await Get.putAsync(() => ReminderService().init());
  await Get.putAsync(() => DeviceService().init());
  Get.put(ProfileController());
  Get.put(TaskController());
  Get.put(CalendarController());
  Get.put(Reader());
  Get.put(VoiceController());
  runApp(const PebblyApp());
}

class PebblyApp extends StatelessWidget {
  const PebblyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    return Obx(() {
      final profile = controller.value;
      final accent = stoneColors[profile.stone];
      return GetMaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(accent, Brightness.light),
        darkTheme: buildTheme(accent, Brightness.dark),
        themeMode: profile.themeMode,
        defaultTransition: Transition.cupertino,
        home: const _Home(),
      );
    });
  }
}

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => Obx(
    () => Get.find<ProfileController>().value.onboarded
        ? const Shell()
        : const WelcomePage(),
  );
}
