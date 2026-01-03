import 'dart:io';
import 'dart:math' as math;
import 'package:image/image.dart' as img;

/// Generates a padded splash image from assets/logo.png to assets/splash_logo.png
/// to avoid cropping on Android 12 and various screen sizes.
///
/// Padding ratio per side is 25% (content occupies ~50% of the square canvas).
/// Output canvas is at least 1024x1024 with transparent background.
Future<void> main(List<String> args) async {
  const inputPath = 'assets/logo.png';
  const outputPath = 'assets/splash_logo.png';
  const perSidePaddingRatio = 0.25; // 25% per side for safer non-cropping margins
  const minCanvas = 1152; // ensure high-resolution output per Android 12 guidance (~1152px)

  if (!File(inputPath).existsSync()) {
    stderr.writeln('Input not found: $inputPath');
    exit(1);
  }

  final bytes = await File(inputPath).readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    stderr.writeln('Failed to decode input image: $inputPath');
    exit(2);
  }

  final maxSide = math.max(decoded.width, decoded.height);
  final canvasSize = math.max(minCanvas, maxSide);
  final contentMax = (canvasSize * (1 - 2 * perSidePaddingRatio)).round();

  // Scale to fit within contentMax preserving aspect ratio
  final scale = math.min(contentMax / decoded.width, contentMax / decoded.height);
  final scaledW = (decoded.width * scale).round();
  final scaledH = (decoded.height * scale).round();
  final resized = img.copyResize(
    decoded,
    width: scaledW,
    height: scaledH,
    interpolation: img.Interpolation.linear,
  );

  // Primary color background canvas to avoid black edges (#1E93AB)
  final canvas = img.Image(width: canvasSize, height: canvasSize);
  img.fill(canvas, color: img.ColorRgba8(0x1E, 0x93, 0xAB, 0xFF));

  final dx = ((canvasSize - scaledW) / 2).round();
  final dy = ((canvasSize - scaledH) / 2).round();
  img.compositeImage(canvas, resized, dstX: dx, dstY: dy);

  final outBytes = img.encodePng(canvas);
  await File(outputPath).writeAsBytes(outBytes);

  stdout.writeln('Generated padded splash image: $outputPath');
  stdout.writeln('Canvas: ${canvas.width}x${canvas.height}, content: ${resized.width}x${resized.height}, padding ratio: $perSidePaddingRatio');
}
