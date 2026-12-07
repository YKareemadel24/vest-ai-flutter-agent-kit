import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/local_wardrobe.dart';
import '../../auth/cloud_account.dart';

final clothingProcessingProvider = Provider<ClothingProcessing?>((ref) {
  const enabled = bool.fromEnvironment('CLOTHING_PROCESSING_ENABLED');
  final client = ref.watch(cloudAccountProvider);
  if (!enabled || client == null || client.auth.currentUser == null) {
    return null;
  }
  return SupabaseClothingProcessing(client, client.auth.currentUser!.id);
});

class ReviewedPhoto {
  const ReviewedPhoto(this.bytes, this.media, this.attributes);
  final Uint8List bytes;
  final ({String cutout, String thumbnail}) media;
  final Map<String, dynamic> attributes;
}

abstract interface class ClothingProcessing {
  Future<ReviewedPhoto> process({
    required Uint8List photo,
    required String itemId,
    required String key,
    required bool retry,
    required bool Function() active,
    required void Function(String) onStatus,
  });
}

class SupabaseClothingProcessing implements ClothingProcessing {
  SupabaseClothingProcessing(this.client, this.owner);
  final SupabaseClient client;
  final String owner;
  static const _networkTimeout = Duration(seconds: 30);

  @override
  Future<ReviewedPhoto> process({
    required Uint8List photo,
    required String itemId,
    required String key,
    required bool retry,
    required bool Function() active,
    required void Function(String) onStatus,
  }) async {
    void checkActive() {
      if (!active() || client.auth.currentUser?.id != owner) {
        throw const WardrobeProblem('Photo processing was interrupted.');
      }
    }

    checkActive();
    if (photo.isEmpty || photo.length > LocalWardrobe.maxPhotoBytes) {
      throw const WardrobeProblem('Choose a photo under 5 MB.');
    }
    final folder = '$owner/$itemId/';
    final source = '$folder$key.png';
    final bucket = client.storage.from('wardrobe-media');
    onStatus('Uploading photo…');
    try {
      await bucket
          .uploadBinary(
            source,
            photo,
            fileOptions: const FileOptions(contentType: 'image/png'),
          )
          .timeout(_networkTimeout);
    } on StorageException catch (e) {
      // A previous request may have succeeded before its response arrived.
      if (!(retry &&
          (e.statusCode == '409' ||
              e.error == 'Duplicate' ||
              e.error == 'ResourceAlreadyExists'))) {
        rethrow;
      }
    }
    checkActive();
    onStatus('Processing photo…');
    Future<Map> request({String? job}) async {
      checkActive();
      try {
        final result = await client.functions
            .invoke(
              'process-clothing',
              method: job == null ? HttpMethod.post : HttpMethod.get,
              queryParameters: job == null ? null : {'job_id': job},
              body: job == null
                  ? {
                      'storage_path': source,
                      'client_item_id': itemId,
                      'idempotency_key': key,
                      'retry': retry,
                    }
                  : null,
            )
            .timeout(_networkTimeout);
        return result.data as Map;
      } on FunctionException catch (e) {
        final body = e.details;
        final detail = body is Map ? body['error'] : null;
        final code = detail is Map ? detail['code'] : null;
        if (code == 'draft_expired' || code == 'attempts_exhausted') {
          throw const WardrobeProblem(
            'This photo has no processing attempts left. Choose a new photo or save manually.',
          );
        }
        if (e.status == 429) {
          throw const WardrobeProblem(
            'Processing limit reached. Save manually or try again later.',
          );
        }
        if (e.status == 401) {
          throw const WardrobeProblem('Sign in again to process a photo.');
        }
        rethrow;
      }
    }

    var state = await request();
    final job = state['job_id'] as String;
    final elapsed = Stopwatch()..start();
    while (state['status'] == 'processing' || state['status'] == 'pending') {
      if (elapsed.elapsed > const Duration(minutes: 2)) {
        throw const WardrobeProblem(
          'Processing timed out. Retry to check this photo or save manually.',
        );
      }
      await Future<void>.delayed(
        Duration(seconds: elapsed.elapsed.inSeconds < 8 ? 1 : 3),
      );
      state = await request(job: job);
    }
    checkActive();
    if (state['status'] != 'review_required' &&
        state['status'] != 'completed') {
      throw WardrobeProblem(switch (state['failure_code']) {
        'invalid_image' ||
        'unsupported_media_type' => 'Choose another photo or save manually.',
        'draft_expired' =>
          'This draft expired. Choose the photo again or save manually.',
        _ => 'Processing failed. Retry or keep your current photo.',
      });
    }
    String artifact(String field) {
      final path = state[field];
      if (path is! String ||
          !path.startsWith(folder) ||
          path == source ||
          !RegExp(r'^[0-9a-f-]{36}\.png$')
              .hasMatch(path.substring(folder.length))) {
        throw const WardrobeProblem(
          'The processed photo is unavailable. Retry or save manually.',
        );
      }
      return path;
    }

    final media = (
      cutout: artifact('cutout_path'),
      thumbnail: artifact('thumbnail_path'),
    );
    if (media.cutout == media.thumbnail) {
      throw const FormatException('Invalid artifacts');
    }
    final bytes = await bucket.download(media.cutout).timeout(_networkTimeout);
    if (bytes.isEmpty || bytes.length > LocalWardrobe.maxPhotoBytes) {
      throw const FormatException('Invalid cutout');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        if (w * h > 4000000) {
          throw const FormatException('Invalid cutout dimensions');
        }
        return const ui.TargetImageSize(width: 1);
      },
    );
    try {
      (await codec.getNextFrame()).image.dispose();
    } finally {
      codec.dispose();
    }
    checkActive();
    return ReviewedPhoto(
      bytes,
      media,
      Map<String, dynamic>.from(state['suggested_attributes'] as Map? ?? {}),
    );
  }
}
