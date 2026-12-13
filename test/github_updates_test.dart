import 'dart:convert';

import 'package:ai_wardrobe_app/features/update/data/update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vest/updates');
  const repo = 'YKareemadel24/vest-ai-flutter-agent-kit';
  const url =
      'https://github.com/$repo/releases/download/v1.2.3/vest-ai-42.apk';
  final digest = 'ab' * 32;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, Object> asset;
  late GithubUpdates service;
  late List<MethodCall> installs;
  late int installed;
  late String result;
  late int status;

  setUp(() {
    installed = 41;
    result = 'opened';
    status = 200;
    installs = [];
    asset = {
      'name': 'vest-ai-42.apk',
      'size': 1000,
      'browser_download_url': url,
      'digest': 'sha256:$digest',
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'build') return installed;
      installs.add(call);
      return result;
    });
    service = GithubUpdates(
      MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.github.com/repos/$repo/releases/latest',
        );
        return http.Response(
          jsonEncode({
            'draft': false,
            'prerelease': false,
            'tag_name': 'v1.2.3',
            'assets': [asset],
          }),
          status,
        );
      }),
    );
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    service.client.close();
  });

  test(
    'only a user action hands the verified release metadata to Android',
    () async {
      final offer = (await service.check() as UpdateFound).offer;
      expect(offer.flow, UpdateFlow.standalone);
      expect(offer.token, 'apk:42');
      expect(offer.version, 'v1.2.3');
      expect(installs, isEmpty);
      result = 'permission';
      expect(await service.updateNow(offer), UpdateOutcome.permissionNeeded);
      expect(installs.single.method, 'install');
      expect(installs.single.arguments, {
        'url': url,
        'digest': digest,
        'build': 42,
        'size': 1000,
      });
      result = 'opened';
      expect(await service.updateNow(offer), UpdateOutcome.accepted);
      result = 'error';
      expect(await service.updateNow(offer), UpdateOutcome.failed);
    },
  );

  test('never offers the current build or a downgrade', () async {
    for (installed in [42, 43]) {
      expect(await service.check(), isA<UpToDate>());
    }
    expect(installs, isEmpty);
  });

  test(
    'rejects unsupported or unsafe metadata and unreachable releases',
    () async {
      for (final entry in <String, Object>{
        'name': 'another.apk',
        'browser_download_url': 'https://example.org/vest-ai-42.apk',
        'digest': 'sha256:abc',
        'size': 300000001,
      }.entries) {
        final previous = asset[entry.key]!;
        asset[entry.key] = entry.value;
        expect(await service.check(), isA<UpdateCheckFailed>());
        asset[entry.key] = previous;
      }
      status = 404;
      expect(await service.check(), isA<NoPublishedRelease>());
      for (status in [403, 503]) {
        expect(await service.check(), isA<UpdateCheckFailed>());
      }
      expect(installs, isEmpty);
    },
  );
}
