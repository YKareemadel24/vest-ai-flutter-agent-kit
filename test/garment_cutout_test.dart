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
      final cutout = await makeGarmentCutout(original);
      expect(cutout, isNotNull);
      final codec = await ui.instantiateImageCodec(cutout!);
      addTearDown(codec.dispose);
      final frame = await codec.getNextFrame();
      addTearDown(frame.image.dispose);
      final rgba = (await frame.image.toByteData())!;
      expect(rgba.getUint8(3), 0);
      expect(rgba.getUint32((24 * 64 + 32) * 4), 0x375379ff);
    },
  );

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
          garmentCutoutProvider.overrideWithValue((_) async => cutout),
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
    await tap('Add');
    await tap('Choose from Photos');
    expect(find.text('On-device cutout preview'), findsOneWidget);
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
