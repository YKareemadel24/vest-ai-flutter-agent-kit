import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../data/local_wardrobe.dart';

final clothingPhotosProvider = Provider<ClothingPhotos>(
  (_) => ClothingPhotos(),
);

class ClothingPhotos {
  final _picker = ImagePicker();

  Future<Uint8List?> pick({required bool camera}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1000,
      maxHeight: 1000,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    return file == null ? null : _prepare(file);
  }

  Future<Uint8List?> recover() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final result = await _picker.retrieveLostData();
    if (result.exception case final error?) throw error;
    final file = result.files?.firstOrNull;
    return file == null ? null : _prepare(file);
  }

  Future<Uint8List> _prepare(XFile file) async {
    if (await file.length() > 32 * 1024 * 1024) {
      throw const WardrobeProblem('Choose a smaller photo.');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(
      await file.readAsBytes(),
    );
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width * height > 64 * 1024 * 1024) {
          throw const WardrobeProblem('Choose a smaller photo.');
        }
        final scale = min(1.0, 1000 / max(width, height));
        return ui.TargetImageSize(
          width: max(1, (width * scale).round()),
          height: max(1, (height * scale).round()),
        );
      },
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const WardrobeProblem('This photo could not be read.');
        }
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
