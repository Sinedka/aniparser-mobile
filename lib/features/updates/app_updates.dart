import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/offline_mode.dart';

/// The fourth component in a debug APK is a build suffix, not another release
/// version. Only real three-part GitHub release tags can become updates.
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.major, this.minor, this.patch);
  final int major, minor, patch;

  static final _tagPattern = RegExp(
    r'^v(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})$',
  );
  static final _installedPattern = RegExp(
    r'^(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})(?:\.\d{1,9})?$',
  );

  static ReleaseVersion? parse(String value, {bool tag = false}) {
    final parts = (tag ? _tagPattern : _installedPattern).firstMatch(value);
    return parts == null
        ? null
        : ReleaseVersion(
            int.parse(parts[1]!),
            int.parse(parts[2]!),
            int.parse(parts[3]!),
          );
  }

  @override
  int compareTo(ReleaseVersion other) {
    for (final (a, b) in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
    ]) {
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  @override
  String toString() => '$major.$minor.$patch';
}

class AvailableRelease {
  const AvailableRelease(this.version, this.notes, this.beta);
  final ReleaseVersion version;
  final String notes;
  final bool beta;

  String get tag => 'v$version';

  /// Beta releases in this project's repository use ordinary x.y.z tags.
  /// Require an exact APK name for a supported ABI and never trust URLs from
  /// remote release notes or asset metadata.
  static AvailableRelease? newest(
    Object? payload, {
    required ReleaseVersion installed,
    required Set<String> abis,
  }) {
    if (payload is! List) throw const FormatException('Release list expected');
    AvailableRelease? newest;
    for (final row in payload) {
      if (row is! Map || row['draft'] != false || row['tag_name'] is! String) {
        continue;
      }
      final version = ReleaseVersion.parse(row['tag_name'], tag: true);
      if (version == null || version.compareTo(installed) <= 0) continue;
      final assets = row['assets'];
      if (assets is! List ||
          !assets.any(
            (asset) =>
                asset is Map &&
                asset['state'] == 'uploaded' &&
                asset['size'] is int &&
                asset['size'] > 0 &&
                abis.any(
                  (abi) =>
                      asset['name'] == 'aniparser-mobile-$version-$abi.apk',
                ),
          )) {
        continue;
      }
      if (newest != null && version.compareTo(newest.version) <= 0) continue;
      final body = row['body'];
      // Show notes as plain text, not executable HTML or links. Bound UI work.
      final notes = body is String ? body.trim() : '';
      newest = AvailableRelease(
        version,
        notes.length <= 4000 ? notes : '${notes.substring(0, 4000)}…',
        row['prerelease'] == true,
      );
    }
    return newest;
  }
}

/// GitHub's /latest excludes pre-releases. The project publishes beta versions,
/// so query the public list and select the newest valid downloadable version.
Future<Object?> fetchPublicReleases() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await (() async {
      final request = await client.getUrl(
        Uri.https(
          'api.github.com',
          '/repos/Sinedka/aniparser-mobile/releases',
          {'per_page': '10'},
        ),
      );
      request.followRedirects = false;
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'AniParser-Mobile-UpdateCheck');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Release metadata unavailable');
      }
      const limit = 1024 * 1024;
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > limit) {
          throw const FormatException('Release response too large');
        }
        bytes.addAll(chunk);
      }
      return jsonDecode(utf8.decode(bytes));
    })().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}

class AppUpdates extends ChangeNotifier with WidgetsBindingObserver {
  AppUpdates(
    this.offline, {
    required this.enabled,
    Future<Object?> Function()? fetch,
    Future<Map<String, dynamic>?> Function()? readState,
    Future<void> Function(String)? saveDismissal,
    Future<void> Function(String)? openRelease,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? fetchPublicReleases,
       _readState = readState ?? _androidState,
       _saveDismissal = saveDismissal ?? _androidDismiss,
       _openRelease = openRelease ?? _androidOpen,
       _clock = clock ?? DateTime.now;

  final OfflineMode offline;
  final bool enabled;
  final Future<Object?> Function() _fetch;
  final Future<Map<String, dynamic>?> Function() _readState;
  final Future<void> Function(String) _saveDismissal;
  final Future<void> Function(String) _openRelease;
  final DateTime Function() _clock;
  static const _channel = OptionalMethodChannel('aniparser/updates');
  static Future<Map<String, dynamic>?> _androidState() =>
      _channel.invokeMapMethod<String, dynamic>('state');
  static Future<void> _androidDismiss(String tag) =>
      _channel.invokeMethod<void>('dismiss', tag);
  static Future<void> _androidOpen(String tag) =>
      _channel.invokeMethod<void>('openRelease', tag);

  String? currentVersion;
  String? _dismissedTag;
  AvailableRelease? available;
  bool checking = false, checked = false, failed = false;
  bool _closed = false, _started = false;
  DateTime? _lastAttempt;

  bool get canCheck => enabled && offline.ready && !offline.active;
  bool get showBanner =>
      canCheck && available != null && available!.tag != _dismissedTag;

  void start() {
    if (!enabled || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    offline.addListener(_connectionChanged);
    unawaited(check());
  }

  void _connectionChanged() {
    if (_closed) return;
    notifyListeners();
    if (canCheck) unawaited(check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  Future<void> check({bool force = false}) async {
    if (_closed || !canCheck || checking) return;
    final now = _clock();
    final last = _lastAttempt;
    final interval = force
        ? const Duration(seconds: 10)
        : failed
        ? const Duration(minutes: 15)
        : const Duration(hours: 6);
    if (last != null && now.difference(last) < interval) return;
    _lastAttempt = now;
    checking = true;
    failed = false;
    notifyListeners();
    try {
      final state = await _readState().timeout(const Duration(seconds: 3));
      if (_closed) return;
      currentVersion = state?['version'] as String?;
      final installed = ReleaseVersion.parse(currentVersion ?? '');
      final abis = (state?['abis'] is List)
          ? (state!['abis'] as List).whereType<String>().toSet()
          : <String>{};
      if (installed == null || abis.isEmpty) {
        throw const FormatException('Installed version unavailable');
      }
      _dismissedTag ??= state?['dismissed'] as String?;
      if (!canCheck) {
        _lastAttempt = null;
        return;
      }
      final payload = await _fetch().timeout(const Duration(seconds: 16));
      if (_closed) return;
      if (!canCheck) {
        _lastAttempt = null;
        return;
      }
      available = AvailableRelease.newest(
        payload,
        installed: installed,
        abis: abis,
      );
      checked = true;
    } catch (_) {
      // Updates are optional and must never block startup or break offline use.
      failed = true;
    } finally {
      if (!_closed) {
        checking = false;
        notifyListeners();
      }
    }
  }

  Future<void> dismiss(AvailableRelease release) async {
    if (_closed) return;
    _dismissedTag = release.tag;
    notifyListeners();
    try {
      await _saveDismissal(release.tag);
    } catch (_) {
      // At minimum remember it for the current process.
    }
  }

  Future<void> open(AvailableRelease release) async {
    await _openRelease(release.tag);
  }

  @override
  void dispose() {
    _closed = true;
    if (_started) {
      offline.removeListener(_connectionChanged);
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}

class UpdateScope extends InheritedNotifier<AppUpdates> {
  const UpdateScope(AppUpdates updates, {super.key, required super.child})
    : super(notifier: updates);

  static AppUpdates? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}
