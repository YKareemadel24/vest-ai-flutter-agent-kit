import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef GarmentCutout = ({Uint8List bytes, String colorHex});

final garmentCutoutProvider =
    Provider<Future<GarmentCutout?> Function(Uint8List)>(
      (_) => makeGarmentCutout,
    );

Future<GarmentCutout?> makeGarmentCutout(Uint8List photo) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(photo);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width > 1000 || height > 1000) {
          throw const FormatException('Photo exceeds the cutout size limit.');
        }
        return ui.TargetImageSize(width: width, height: height);
      },
    );
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) return null;
        final width = image.width;
        final height = image.height;
        final cleared = await compute(_clearBackground, (
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          width,
          height,
        ));
        if (cleared == null) return null;
        final (rgba, colorHex) = cleared;
        final result = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          rgba,
          width,
          height,
          ui.PixelFormat.rgba8888,
          result.complete,
        );
        final cutout = await result.future;
        try {
          final png = await cutout.toByteData(format: ui.ImageByteFormat.png);
          final bytes = png?.buffer.asUint8List(
            png.offsetInBytes,
            png.lengthInBytes,
          );
          return bytes == null ? null : (bytes: bytes, colorHex: colorHex);
        } finally {
          cutout.dispose();
        }
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return null;
  }
}

// shortcut: heuristic flood from the border with an adaptive tolerance;
// handles uneven/gradient backgrounds and low-contrast garment edges, and
// rejects cluttered borders rather than guessing. Upgrade to a segmentation
// model for arbitrary scenes.
(Uint8List, String)? _clearBackground((Uint8List, int, int) image) {
  final (rgba, width, height) = image;
  final pixels = width * height;
  if (width < 16 || height < 16) return null;
  final edge = [
    for (var x = 0; x < width; x++) ...[x, pixels - width + x],
    for (var y = 1; y < height - 1; y++) ...[y * width, (y + 1) * width - 1],
  ];
  if (edge.any((pixel) => rgba[pixel * 4 + 3] != 255)) return null;

  int medianChannel(int channel) {
    final values = [for (final pixel in edge) rgba[pixel * 4 + channel]]
      ..sort();
    return values[values.length ~/ 2];
  }

  final red = medianChannel(0);
  final green = medianChannel(1);
  final blue = medianChannel(2);
  int spread(int pixel) {
    final offset = pixel * 4;
    final r = (rgba[offset] - red).abs();
    final g = (rgba[offset + 1] - green).abs();
    final b = (rgba[offset + 2] - blue).abs();
    return r > g ? (r > b ? r : b) : (g > b ? g : b);
  }

  final deviations = [for (final pixel in edge) spread(pixel)]..sort();
  final p90 = deviations[deviations.length * 9 ~/ 10];
  if (p90 > 80) return null;
  final tolerance = (p90 + 16).clamp(24, 64);

  final seeds = edge.where((pixel) => spread(pixel) <= tolerance).toList();
  if (seeds.length * 5 < edge.length * 3) return null;

  int step(int a, int b) {
    final oa = a * 4, ob = b * 4;
    final r = (rgba[oa] - rgba[ob]).abs();
    final g = (rgba[oa + 1] - rgba[ob + 1]).abs();
    final bl = (rgba[oa + 2] - rgba[ob + 2]).abs();
    return r > g ? (r > bl ? r : bl) : (g > bl ? g : bl);
  }

  final cleared = Uint8List(pixels);
  final queue = Int32List(pixels);
  var length = 0;
  void enqueue(int pixel) {
    if (cleared[pixel] == 0) {
      cleared[pixel] = 1;
      queue[length++] = pixel;
    }
  }

  void tryEnter(int pixel, int from) {
    if (cleared[pixel] == 0 &&
        spread(pixel) <= tolerance &&
        step(from, pixel) <= 12) {
      enqueue(pixel);
    }
  }

  for (final pixel in seeds) {
    enqueue(pixel);
  }
  for (var i = 0; i < length; i++) {
    final pixel = queue[i];
    final column = pixel % width;
    if (column > 0) tryEnter(pixel - 1, pixel);
    if (column < width - 1) tryEnter(pixel + 1, pixel);
    if (pixel >= width) tryEnter(pixel - width, pixel);
    if (pixel < pixels - width) tryEnter(pixel + width, pixel);
  }
  if (length * 10 < pixels || length * 100 > pixels * 97) return null;
  for (var i = 0; i < length; i++) {
    final offset = queue[i] * 4;
    rgba.fillRange(offset, offset + 4, 0);
  }

  // Dominant garment colour: average the most populated coarse colour bin
  // over the pixels that were kept. Offered as an editable suggestion only.
  final counts = Int32List(4096);
  final sums = Int32List(4096 * 3);
  for (var pixel = 0; pixel < pixels; pixel++) {
    if (cleared[pixel] != 0) continue;
    final offset = pixel * 4;
    final bin =
        ((rgba[offset] >> 4) << 8) |
        ((rgba[offset + 1] >> 4) << 4) |
        (rgba[offset + 2] >> 4);
    counts[bin]++;
    sums[bin * 3] += rgba[offset];
    sums[bin * 3 + 1] += rgba[offset + 1];
    sums[bin * 3 + 2] += rgba[offset + 2];
  }
  var best = 0;
  for (var bin = 1; bin < counts.length; bin++) {
    if (counts[bin] > counts[best]) best = bin;
  }
  if (counts[best] == 0) return null;
  String channel(int value) =>
      value.toRadixString(16).padLeft(2, '0').toUpperCase();
  final colorHex =
      '#${channel(sums[best * 3] ~/ counts[best])}'
      '${channel(sums[best * 3 + 1] ~/ counts[best])}'
      '${channel(sums[best * 3 + 2] ~/ counts[best])}';
  return (rgba, colorHex);
}
