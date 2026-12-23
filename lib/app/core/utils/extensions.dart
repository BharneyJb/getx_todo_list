import 'package:get/get.dart';

import '../material.dart';

extension PercentSized on double {
  double get hp => (Get.height / 100) * this;
  double get wp => (Get.width / 100) * this;
}

extension ResponsiveText on double {
  double get sp => (Get.width / 100) * (this / 3);
}

extension HexColor on Color {
  static Color fromHex(String hexString) {
    final buffer = StringBuffer();
    if (hexString.length == 6 || hexString.length == 7) buffer.write('ff');
    buffer.write(hexString.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  }

  String toHex({bool leadingHashSign = true}) =>
      '${leadingHashSign ? '#' : ''}'
      '${toARGB32().toRadixString(16).padLeft(8, '0')}';
}
