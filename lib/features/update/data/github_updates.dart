part of 'update_service.dart';

class NoPublishedRelease extends UpdateReport {
  const NoPublishedRelease();
}

class _ApkOffer extends UpdateOffer {
  _ApkOffer(this.build, this.url, this.digest, this.size, String tag)
    : super(flow: UpdateFlow.standalone, token: 'apk:$build', version: tag);

  final int build;
  final String url;
  final String digest;
  final int size;
}

/// Only the standalone Android build registers this installer channel.
class GithubUpdates implements UpdateService {
  GithubUpdates(this.client);
  final http.Client client;
  static const _channel = MethodChannel('vest/updates');
  static const _repo = 'YKareemadel24/vest-ai-flutter-agent-kit';

  @override
  bool get supported => true;

  @override
  Future<UpdateReport> check() async {
    try {
      final installed = await _channel.invokeMethod<int>('build');
      if (installed == null) return const UpdateCheckFailed();
      final response = await client
          .get(
            Uri.https('api.github.com', '/repos/$_repo/releases/latest'),
            headers: {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Vest-AI',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 404) return const NoPublishedRelease();
      if (response.statusCode != 200) return const UpdateCheckFailed();
      final release = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      final tag = release['tag_name'] as String;
      if (release['draft'] != false ||
          release['prerelease'] != false ||
          !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.+_-]{0,63}$').hasMatch(tag)) {
        return const UpdateCheckFailed();
      }
      final name = RegExp(r'^vest-ai-([1-9][0-9]{0,9})\.apk$');
      final asset = (release['assets'] as List).whereType<Map>().singleWhere(
        (a) => name.hasMatch(a['name'] as String),
      );
      final file = asset['name'] as String;
      final build = int.parse(name.firstMatch(file)![1]!);
      if (build <= installed) return const UpToDate();
      final url = asset['browser_download_url'] as String;
      final size = asset['size'] as int;
      final digest = asset['digest'] as String;
      if (Uri.parse(url) !=
              Uri.https('github.com', '/$_repo/releases/download/$tag/$file') ||
          size <= 0 ||
          size > 300000000 ||
          !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
        return const UpdateCheckFailed();
      }
      return UpdateFound(_ApkOffer(build, url, digest.substring(7), size, tag));
    } catch (_) {
      return const UpdateCheckFailed();
    }
  }

  @override
  Future<UpdateOutcome> updateNow(UpdateOffer offer) async {
    if (offer is! _ApkOffer) return UpdateOutcome.failed;
    try {
      final result = await _channel.invokeMethod<String>('install', {
        'url': offer.url,
        'digest': offer.digest,
        'size': offer.size,
        'build': offer.build,
      });
      return switch (result) {
        'opened' => UpdateOutcome.accepted,
        'permission' => UpdateOutcome.permissionNeeded,
        _ => UpdateOutcome.failed,
      };
    } catch (_) {
      return UpdateOutcome.failed;
    }
  }

  @override
  Stream<InstallState> get installs => const Stream.empty();
  @override
  Future<UpdateOutcome> download(UpdateOffer offer) async =>
      UpdateOutcome.failed;
  @override
  Future<UpdateOutcome> restart(UpdateOffer offer) async =>
      UpdateOutcome.failed;
}
