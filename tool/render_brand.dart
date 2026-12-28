// Draws the app icon, splash and notification images from the same code that
// draws pebbles in the app. After changing how they look, run:
//   flutter test tool/render_brand.dart
// It needs ffmpeg.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/theme.dart';
import 'package:getx_todo_list/app/widgets/pebble.dart';

const res = 'android/app/src/main/res';
const iosAssets = 'ios/Runner/Assets.xcassets';
const densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};
final pebble = stoneColors[0];
final background = stoneColors[3];

Future<void> save(
  String path,
  Size size,
  double scale,
  void Function(Canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder)..scale(scale));
  final image = await recorder.endRecording().toImage(
    (size.width * scale).round(),
    (size.height * scale).round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// The pebble's body and face, centred in a square of [side].
void drawPebble(Canvas canvas, double side, double width) {
  final rect = Rect.fromCenter(
    center: Offset(side / 2, side / 2),
    width: width,
    height: width * 0.82,
  );
  paintStone(canvas, rect, pebble, 7);
  paintFace(canvas, rect, pebble, mood: PebbleMood.happy);
}

/// A one-colour pebble with its face cut out.
void drawSilhouette(Canvas canvas, double side, double width) {
  final rect = Rect.fromCenter(
    center: Offset(side / 2, side / 2),
    width: width,
    height: width * 0.82,
  );
  canvas.saveLayer(null, Paint());
  canvas.drawPath(stonePath(rect, 7), Paint()..color = Colors.white);
  canvas.saveLayer(null, Paint()..blendMode = BlendMode.dstOut);
  paintFace(canvas, rect, Colors.white, mood: PebbleMood.happy, blink: 0.5);
  canvas.restore();
  canvas.restore();
}

void main() {
  test('render', () async {
    for (final MapEntry(key: name, value: scale) in densities.entries) {
      // Before Android 8, the icon is a single image with its own shape.
      await save(
        '$res/mipmap-$name/ic_launcher.png',
        const Size(48, 48),
        scale,
        (canvas) {
          canvas.drawRRect(
            RRect.fromLTRBR(2, 2, 46, 46, const Radius.circular(11)),
            Paint()..color = background,
          );
          drawPebble(canvas, 48, 32);
        },
      );
      // Adaptive layers are 108dp, of which only the middle 66dp always shows.
      const layer = Size(108, 108);
      await save(
        '$res/mipmap-$name/ic_launcher_foreground.png',
        layer,
        scale,
        (canvas) => drawPebble(canvas, 108, 58),
      );
      await save(
        '$res/mipmap-$name/ic_launcher_monochrome.png',
        layer,
        scale,
        (canvas) => drawSilhouette(canvas, 108, 58),
      );
      await save(
        '$res/drawable-$name/splash_pebble.png',
        const Size(150, 150),
        scale,
        (canvas) => drawPebble(canvas, 150, 140),
      );
      await save(
        '$res/drawable-$name/ic_notification.png',
        const Size(24, 24),
        scale,
        (canvas) => drawSilhouette(canvas, 24, 22),
      );
    }
    for (final scale in const [1.0, 2.0, 3.0]) {
      final suffix = scale == 1 ? '' : '@${scale.round()}x';
      await save(
        '$iosAssets/LaunchImage.imageset/LaunchImage$suffix.png',
        const Size(150, 150),
        scale,
        (canvas) => drawPebble(canvas, 150, 140),
      );
    }
    // An iPhone rounds the corners itself and makes every other size.
    const icon = '$iosAssets/AppIcon.appiconset/Icon-App-1024x1024@1x.png';
    await save(icon, const Size(1024, 1024), 1, (canvas) {
      canvas.drawPaint(Paint()..color = background);
      drawPebble(canvas, 1024, 700);
    });
    // The App Store refuses icons that could be see-through.
    const opaque = 'build/icon.png';
    Directory('build').createSync();
    final result = Process.runSync('ffmpeg', [
      ...['-y', '-loglevel', 'error', '-i', icon],
      ...['-pix_fmt', 'rgb24', opaque],
    ]);
    if (result.exitCode != 0) throw Exception(result.stderr);
    File(opaque).renameSync(icon);
    await save('store/graphics/icon-512.png', const Size(512, 512), 1, (
      canvas,
    ) {
      canvas.drawPaint(Paint()..color = background);
      drawPebble(canvas, 512, 350);
    });
  });
}
