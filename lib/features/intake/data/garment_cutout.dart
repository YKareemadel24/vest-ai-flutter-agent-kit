import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final garmentCutoutProvider = Provider<Future<Uint8List?> Function(Uint8List)>(
  (_) => makeGarmentCutout,
);

Future<Uint8List?> makeGarmentCutout(Uint8List photo) async {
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
        final rgba = await compute(_clearBackground, (
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          width,
          height,
        ));
        if (rgba == null) return null;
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
          return png?.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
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

// shortcut: requires a plain border and a contrasting garment, upgrade for busy backgrounds.
Uint8List? _clearBackground((Uint8List, int, int) image) {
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
  bool matchesBackground(int pixel) {
    final offset = pixel * 4;
    return (rgba[offset] - red).abs() <= 24 &&
        (rgba[offset + 1] - green).abs() <= 24 &&
        (rgba[offset + 2] - blue).abs() <= 24;
  }

  final seeds = edge.where(matchesBackground).toList();
  if (seeds.length * 10 < edge.length * 9) return null;

  final cleared = Uint8List(pixels);
  final queue = Int32List(pixels);
  var length = 0;
  void enqueue(int pixel) {
    if (cleared[pixel] == 0 && matchesBackground(pixel)) {
      cleared[pixel] = 1;
      queue[length++] = pixel;
    }
  }

  for (final pixel in seeds) {
    enqueue(pixel);
  }
  for (var i = 0; i < length; i++) {
    final pixel = queue[i];
    final column = pixel % width;
    if (column > 0) enqueue(pixel - 1);
    if (column < width - 1) enqueue(pixel + 1);
    if (pixel >= width) enqueue(pixel - width);
    if (pixel < pixels - width) enqueue(pixel + width);
  }
  if (length * 10 < pixels || length * 100 > pixels * 97) return null;
  for (var i = 0; i < length; i++) {
    final offset = queue[i] * 4;
    rgba.fillRange(offset, offset + 4, 0);
  }
  return rgba;
}
