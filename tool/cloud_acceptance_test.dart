import 'dart:convert';

import 'package:ai_wardrobe_app/data/cloud_wardrobe.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

// Run explicitly against two dedicated, confirmed development accounts.
void main() {
  test(
    'account wardrobe, signed photo and plan survive a fresh sign-in',
    () async {
      const url = String.fromEnvironment('SUPABASE_URL');
      const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
      const emailA = String.fromEnvironment('TEST_EMAIL_A'),
          passwordA = String.fromEnvironment('TEST_PASSWORD_A');
      const emailB = String.fromEnvironment('TEST_EMAIL_B'),
          passwordB = String.fromEnvironment('TEST_PASSWORD_B');
      expect(
        [
          url,
          key,
          emailA,
          passwordA,
          emailB,
          passwordB,
        ].every((s) => s.isNotEmpty),
        isTrue,
        reason: 'Supply two dedicated development accounts.',
      );
      expect(emailA, isNot(emailB));
      Future<SupabaseClient> login(String email, String password) async {
        final client = SupabaseClient(url, key);
        addTearDown(client.dispose);
        await client.auth.signInWithPassword(email: email, password: password);
        return client;
      }

      final a = await login(emailA, passwordA),
          b = await login(emailB, passwordB);
      final owner = a.auth.currentUser!.id;
      final repo = CloudWardrobe(SupabaseWardrobeGateway(a, owner));
      addTearDown(repo.dispose);
      final date = DateTime(2099, 1, 1);
      final start = await repo.initialize(date);
      expect(start.items, isEmpty, reason: 'Use an empty dedicated account A.');
      final ids = List.generate(4, (_) => const Uuid().v4());
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/WZkAAAAASUVORK5CYII=',
      );
      addTearDown(() async {
        for (final id in ids.take(3)) {
          await repo.deleteGarment(id);
        }
      });
      for (var i = 0; i < 3; i++) {
        await repo.saveGarment(
          ClothingItem(
            ids[i],
            'Test piece',
            '',
            ['Tops', 'Bottoms', 'Footwear'][i],
            '#FFFFFF',
            [],
            0,
            hasPhoto: true,
          ),
          photo: png,
        );
      }
      await repo.saveOutfit(
        Outfit(ids[3], 'Test outfit', [
          for (var i = 0; i < 3; i++)
            OutfitPiece(['Top', 'Bottom', 'Footwear'][i], ids[i]),
        ]),
      );
      await repo.schedule(date, ids[3], expected: null);
      final another = await login(emailA, passwordA);
      final restored = CloudWardrobe(SupabaseWardrobeGateway(another, owner));
      addTearDown(restored.dispose);
      expect((await restored.initialize(date)).forDate(date)?.id, ids[3]);
      expect(await restored.watchPhoto(ids.first).first, png);
      final mine = await SupabaseWardrobeGateway(a, owner).read();
      final theirs = await SupabaseWardrobeGateway(
        b,
        b.auth.currentUser!.id,
      ).read();
      expect(theirs.wardrobe.items.any((i) => ids.contains(i.id)), isFalse);
      await expectLater(
        b.storage
            .from('wardrobe-media')
            .createSignedUrl(mine.media[ids.first]!, 60),
        throwsA(isA<StorageException>()),
      );
    },
  );
}
