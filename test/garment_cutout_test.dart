import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/intake/data/garment_cutout.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'makes the plain background transparent around a contrasting shirt',
    () async {
      final original = await _photo((canvas) {
        final shirt = ui.Paint()..color = const ui.Color(0xff375379);
        canvas.drawRect(const ui.Rect.fromLTWH(19, 9, 26, 41), shirt);
        canvas.drawRect(const ui.Rect.fromLTWH(9, 9, 46, 15), shirt);
      });
      final result = await makeGarmentCutout(original);
      expect(result, isNotNull);
      expect(result!.colorHex, '#375379');
      final cutout = result.bytes;
      final codec = await ui.instantiateImageCodec(cutout);
      addTearDown(codec.dispose);
      final frame = await codec.getNextFrame();
      addTearDown(frame.image.dispose);
      final rgba = (await frame.image.toByteData())!;
      expect(rgba.getUint8(3), 0);
      expect(rgba.getUint32((24 * 64 + 32) * 4), 0x375379ff);
    },
  );

  test('clears a gradient background around the garment', () async {
    final original = await _photo((canvas) {
      final gradient = ui.Gradient.linear(
        const ui.Offset(0, 0),
        const ui.Offset(64, 0),
        [const ui.Color(0xffa9a294), const ui.Color(0xfff5f1e6)],
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 64),
        ui.Paint()..shader = gradient,
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(19, 9, 26, 41),
        ui.Paint()..color = const ui.Color(0xff375379),
      );
    });
    final result = await makeGarmentCutout(original);
    expect(result, isNotNull);
    expect(result!.colorHex, '#375379');
    final cutout = result.bytes;
    expect(await _alphaAt(cutout, 0, 0), 0);
    expect(await _alphaAt(cutout, 63, 63), 0);
    expect(await _argbAt(cutout, 32, 24), 0x375379ff);
  });

  test('keeps a garment whose colour is close to the background', () async {
    final original = await _photo((canvas) {
      canvas.drawRect(
        const ui.Rect.fromLTWH(19, 9, 26, 41),
        ui.Paint()..color = const ui.Color(0xffd9d9d2),
      );
    });
    final result = await makeGarmentCutout(original);
    expect(result, isNotNull);
    expect(result!.colorHex, '#D9D9D2');
    final cutout = result.bytes;
    expect(await _alphaAt(cutout, 32, 24), 255);
    expect(await _argbAt(cutout, 32, 24), 0xd9d9d2ff);
    expect(await _alphaAt(cutout, 0, 0), 0);
  });

  test('rejects a cluttered border instead of guessing', () async {
    final original = await _photo((canvas) {
      const colors = [0xffe5484d, 0xff46a758, 0xff3e63dd, 0xfff76b15];
      for (var i = 0; i < 4; i++) {
        final paint = ui.Paint()..color = ui.Color(colors[i]);
        canvas.drawRect(ui.Rect.fromLTWH(i * 16.0, 0, 16, 6), paint);
        canvas.drawRect(ui.Rect.fromLTWH(i * 16.0, 58, 16, 6), paint);
        canvas.drawRect(ui.Rect.fromLTWH(0, i * 16.0, 6, 16), paint);
      }
      canvas.drawRect(
        const ui.Rect.fromLTWH(24, 20, 16, 24),
        ui.Paint()..color = const ui.Color(0xff375379),
      );
    });
    expect(await makeGarmentCutout(original), isNull);
  });

  test('keeps the original available for unclear and uniform photos', () async {
    final busy = await _photo((canvas) {
      canvas.drawRect(
        const ui.Rect.fromLTWH(32, 0, 32, 64),
        ui.Paint()..color = const ui.Color(0xff375379),
      );
    });
    expect(await makeGarmentCutout(busy), isNull);
    expect(await makeGarmentCutout(await _photo((_) {})), isNull);
    expect(await makeGarmentCutout(Uint8List.fromList([1, 2, 3])), isNull);
  });

  testWidgets('previews the cutout and saves the photo the user chose', (
    tester,
  ) async {
    final original = File('assets/demo/linen-shirt.png').readAsBytesSync();
    final cutout = File('assets/demo/pink-tee.png').readAsBytesSync();
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWith((ref) async {
            final database = await newDatabaseFactoryMemory().openDatabase(
              'cutout',
            );
            ref.onDispose(database.close);
            return database;
          }),
          clothingPhotosProvider.overrideWithValue(_PhotoPicker(original)),
          garmentCutoutProvider.overrideWithValue(
            (_) async => (bytes: cutout, colorHex: '#375379'),
          ),
        ],
        child: const WardrobeApp(),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(String label) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap('Skip');
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    await tap('Choose from Photos');
    expect(find.text('On-device cutout preview'), findsOneWidget);
    await tester.ensureVisible(find.text('Use color: #375379'));
    await tester.pumpAndSettle();
    final colorField = tester.widget<TextFormField>(
      find.ancestor(
        of: find.text('Color hex code'),
        matching: find.byType(TextFormField),
      ),
    );
    expect(colorField.controller!.text, '#242124');
    await tester.tap(find.text('Use color: #375379'));
    await tester.pumpAndSettle();
    expect(colorField.controller!.text, '#375379');
    // The suggestion never locks the field: the user can still edit it.
    await tester.enterText(
      find.ancestor(
        of: find.text('Color hex code'),
        matching: find.byType(TextFormField),
      ),
      '#101010',
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'My garment');
    await tap('Use original photo');
    expect(find.text('Original photo'), findsOneWidget);
    await tap('Use cutout');
    expect(find.text('On-device cutout preview'), findsOneWidget);
    await tap('Use original photo');
    await tap('Save item');

    final container = ProviderScope.containerOf(
      tester.element(find.byType(WardrobeApp)),
    );
    final item = container
        .read(wardrobeProvider)
        .singleWhere((item) => item.name == 'My garment');
    final subscription = container.listen(
      garmentPhotoProvider(item.id),
      (_, _) {},
    );
    addTearDown(subscription.close);
    await tester.pumpAndSettle();
    expect(subscription.read().requireValue, original);
  });
}

class _PhotoPicker extends ClothingPhotos {
  _PhotoPicker(this.photo);

  final Uint8List photo;

  @override
  Future<Uint8List?> pick({required bool camera}) async => photo;
}

Future<int> _argbAt(Uint8List png, int x, int y) async {
  final codec = await ui.instantiateImageCodec(png);
  addTearDown(codec.dispose);
  final frame = await codec.getNextFrame();
  addTearDown(frame.image.dispose);
  final rgba = (await frame.image.toByteData())!;
  return rgba.getUint32((y * frame.image.width + x) * 4);
}

Future<int> _alphaAt(Uint8List png, int x, int y) async =>
    await _argbAt(png, x, y) & 0xff;

Future<Uint8List> _photo(void Function(ui.Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xffedece6), ui.BlendMode.src);
  draw(canvas);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(64, 64);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
