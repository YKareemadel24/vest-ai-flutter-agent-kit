import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_processing.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'test_app.dart';

class _Photos extends ClothingPhotos {
  final bytes = File('assets/demo/linen-shirt.png').readAsBytesSync();
  @override
  Future<Uint8List?> pick({required bool camera}) async => bytes;
}

class _Processor implements ClothingProcessing {
  final requests = <({String item, String key, bool retry})>[];
  final result = Completer<ReviewedPhoto>();
  @override
  Future<ReviewedPhoto> process({
    required Uint8List photo,
    required String itemId,
    required String key,
    required bool retry,
    required bool Function() active,
    required void Function(String) onStatus,
  }) async {
    requests.add((item: itemId, key: key, retry: retry));
    onStatus('Processing photo…');
    if (!retry) {
      throw const WardrobeProblem(
        'Processing failed. Retry or keep your current photo.',
      );
    }
    return result.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('account client uploads, polls the same job, and decodes the review artifact', () async {
    const owner = '00000000-0000-4000-8000-000000000001';
    const item = '00000000-0000-4000-8000-000000000002';
    const key = '00000000-0000-4000-8000-000000000003';
    const cutout = '$owner/$item/00000000-0000-4000-8000-000000000004.png';
    const thumb = '$owner/$item/00000000-0000-4000-8000-000000000005.png';
    final bytes = File('assets/demo/pink-tee.png').readAsBytesSync();
    final calls = <String>[];
    http.Response json(Map<String, dynamic> body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
    );
    final client = SupabaseClient(
      'https://wardrobe.invalid',
      'public',
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.implicit,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        if (request.url.path == '/auth/v1/token') {
          return json({
            'access_token': 'test',
            'refresh_token': 'refresh',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': owner,
              'aud': 'authenticated',
              'app_metadata': {},
              'user_metadata': {},
            },
          });
        }
        calls.add(request.method);
        if (request.url.path.startsWith('/storage/v1/')) {
          if (request.method == 'POST') {
            expect(request.url.path, endsWith('$owner/$item/$key.png'));
            return json({'Key': '$owner/$item/$key.png'});
          }
          expect(request.url.path, endsWith(cutout));
          return http.Response.bytes(
            bytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        expect(request.url.path, '/functions/v1/process-clothing');
        if (request.method == 'POST') {
          expect(jsonDecode(request.body), {
            'client_item_id': item,
            'idempotency_key': key,
            'storage_path': '$owner/$item/$key.png',
            'retry': false,
          });
          return json({'job_id': 'job', 'status': 'processing'});
        }
        expect(request.url.queryParameters, {'job_id': 'job'});
        return json({
          'job_id': 'job',
          'status': 'review_required',
          'cutout_path': cutout,
          'thumbnail_path': thumb,
          'suggested_attributes': {'name': 'Pink tee'},
        });
      }),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'user@example.test',
      password: 'fixture',
    );
    final result = await SupabaseClothingProcessing(client, owner).process(
      photo: bytes,
      itemId: item,
      key: key,
      retry: false,
      active: () => true,
      onStatus: (_) {},
    );
    expect(calls, ['POST', 'POST', 'GET', 'GET']);
    expect(result.media, (cutout: cutout, thumbnail: thumb));
    expect(result.bytes, bytes);
    expect(result.attributes['name'], 'Pink tee');
  });
  for (final manual in [true, false]) {
    testWidgets(
      'review preserves edits and ${manual ? "allows manual save" : "applies chosen labels"}',
      (tester) async {
        final photos = _Photos();
        final processor = _Processor();
        await tester.pumpWidget(testApp(photos: photos, processing: processor));
        await tester.pumpAndSettle();
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(WardrobeApp)),
        );
        Future<void> tap(String label) async {
          final finder = find.text(label);
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tester.ensureVisible(find.byTooltip('Add'));
        await tester.tap(find.byTooltip('Add'));
        await tester.pumpAndSettle();
        await tap('Choose from Photos');
        expect(processor.requests, isEmpty);
        final count = scope.read(wardrobeProvider).length;
        await tester.enterText(find.byType(TextFormField).first, 'My garment');
        await tap('Upload and process photo');
        await tap('Retry photo processing');
        final first = processor.requests.first;
        expect(processor.requests.last, (
          item: first.item,
          key: first.key,
          retry: true,
        ));
        final bytes = File('assets/demo/pink-tee.png').readAsBytesSync();
        if (manual) await tap('Continue manually');
        processor.result.complete(
          ReviewedPhoto(
            bytes,
            (cutout: 'cutout', thumbnail: 'thumb'),
            {
              'name': 'Model suggestion',
              'category': 'Dresses',
              'primary_color_hex': '#ABCDEF',
              'style_tags': ['casual'],
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Cutout preview'),
          manual ? findsNothing : findsOneWidget,
        );
        expect(find.text('My garment'), findsOneWidget);
        expect(scope.read(wardrobeProvider).length, count);
        if (!manual) {
          await tap('Use category: Dresses');
          await tap('Add tag: casual');
          await tap('Use color: #ABCDEF');
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Color hex code'),
            '#112233',
          );
        }
        await tap('Save item');
        final item = scope
            .read(wardrobeProvider)
            .singleWhere((item) => item.id == first.item);
        expect(scope.read(wardrobeProvider).length, count + 1);
        if (!manual) expect(item.primaryColorHex, '#112233');
        expect(item.name, 'My garment');
        expect(item.category, manual ? 'Tops' : 'Dresses');
        expect(item.tags, manual ? isEmpty : contains('casual'));
        final subscription = scope.listen(
          garmentPhotoProvider(item.id),
          (_, _) {},
        );
        await tester.pumpAndSettle();
        expect(subscription.read().requireValue, manual ? photos.bytes : bytes);
        subscription.close();
      },
    );
  }
}
