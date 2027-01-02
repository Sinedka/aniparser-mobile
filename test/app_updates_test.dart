import 'package:aniparser_mobile/app/offline_mode.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/updates/app_updates.dart';
import 'package:aniparser_mobile/features/updates/update_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> release(
  String version, {
  bool draft = false,
  bool beta = true,
  String abi = 'arm64-v8a',
  String? name,
  String state = 'uploaded',
  int size = 100,
}) => {
  'tag_name': 'v$version',
  'draft': draft,
  'prerelease': beta,
  'body': '- Исправлены ошибки',
  'html_url': 'https://other.invalid/malicious',
  'assets': [
    {
      'name': name ?? 'aniparser-mobile-$version-$abi.apk',
      'state': state,
      'size': size,
      'browser_download_url': 'https://other.invalid/test.apk',
    },
  ],
};

Map<String, dynamic> installed({String? dismissed}) => {
  'version': '1.0.0.1',
  'abis': ['arm64-v8a', 'armeabi-v7a'],
  'dismissed': dismissed,
};

void main() {
  test(
    'release comparison handles 1.0.0, debug suffix and numeric components',
    () {
      final current = ReleaseVersion.parse('1.0.0.121')!;
      expect(current.compareTo(ReleaseVersion.parse('v1.0.0', tag: true)!), 0);
      expect(
        current.compareTo(ReleaseVersion.parse('v1.0.1', tag: true)!),
        lessThan(0),
      );
      expect(
        ReleaseVersion.parse(
          'v1.10.0',
          tag: true,
        )!.compareTo(ReleaseVersion.parse('v1.9.9', tag: true)!),
        greaterThan(0),
      );
      for (final tag in [
        'v1.0.0.1',
        'v1.0.1-rc.2',
        'v1.0.01',
        'v1.0.1/../../evil',
      ]) {
        expect(ReleaseVersion.parse(tag, tag: true), isNull);
      }
    },
  );

  test(
    'select only newer uploaded releases for installed ABI, including beta',
    () {
      final current = ReleaseVersion.parse('1.0.0.1')!;
      final result = AvailableRelease.newest(
        [
          release('1.0.0'),
          release('2.0.0', draft: true),
          release('1.8.0', abi: 'x86_64'),
          release('1.7.0', name: 'fake-debug.apk'),
          release('1.6.0', state: 'new'),
          release('1.5.0', size: 0),
          release('1.2.0', beta: false),
          release('1.3.0'),
          {'tag_name': 'not-release', 'draft': false},
        ],
        installed: current,
        abis: {'arm64-v8a'},
      );
      expect(result!.tag, 'v1.3.0');
      expect(result.beta, isTrue);
      expect(result.notes, '- Исправлены ошибки');
      expect(
        AvailableRelease.newest(
          [release('1.0.0')],
          installed: current,
          abis: {'arm64-v8a'},
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'automatic check throttles, dismiss persists, manual check still sees update',
    (t) async {
      final offline = OfflineMode(monitor: false);
      var calls = 0;
      var now = DateTime(2027, 1, 2);
      String? dismissed;
      AppUpdates controller() => AppUpdates(
        offline,
        enabled: true,
        fetch: () async {
          calls++;
          return [release('1.1.0')];
        },
        readState: () async => installed(dismissed: dismissed),
        saveDismissal: (tag) async => dismissed = tag,
        clock: () => now,
      );
      final updates = controller();
      await updates.check();
      expect(updates.showBanner, isTrue);
      await updates.check();
      expect(calls, 1);
      await updates.dismiss(updates.available!);
      expect(dismissed, 'v1.1.0');
      expect(updates.showBanner, isFalse);
      now = now.add(const Duration(seconds: 11));
      await updates.check(force: true);
      expect(calls, 2);
      expect(updates.available!.tag, 'v1.1.0');
      expect(updates.showBanner, isFalse);
      updates.dispose();
      final restarted = controller();
      await restarted.check();
      expect(restarted.available, isNotNull);
      expect(restarted.showBanner, isFalse);
      restarted.dispose();
      offline.dispose();
    },
  );

  testWidgets('a newer release is shown after dismissing the previous one', (
    t,
  ) async {
    final offline = OfflineMode(monitor: false);
    var latest = '1.1.0';
    var now = DateTime(2027, 1, 2);
    final updates = AppUpdates(
      offline,
      enabled: true,
      fetch: () async => [release(latest)],
      readState: () async => installed(dismissed: 'v1.1.0'),
      clock: () => now,
    );
    await updates.check();
    expect(updates.showBanner, isFalse);
    latest = '1.2.0';
    now = now.add(const Duration(hours: 7));
    await updates.check();
    expect(updates.available!.tag, 'v1.2.0');
    expect(updates.showBanner, isTrue);
    updates.dispose();
    offline.dispose();
  });

  testWidgets(
    'manual offline prevents network; unavailable GitHub does not break UI',
    (t) async {
      final offline = OfflineMode(monitor: false);
      int calls = 0;
      final updates = AppUpdates(
        offline,
        enabled: true,
        fetch: () async {
          calls++;
          throw const FormatException('bad response');
        },
        readState: () async => installed(),
      );
      await offline.setManual(true);
      await updates.check(force: true);
      expect(calls, 0);
      await offline.setManual(false);
      await updates.check();
      expect(calls, 1);
      expect(updates.failed, isTrue);
      expect(updates.showBanner, isFalse);
      await updates.check();
      expect(calls, 1);
      updates.dispose();
      offline.dispose();
    },
  );

  testWidgets(
    'visible banner, release details and manual update after hiding',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 690);
      t.platformDispatcher.textScaleFactorTestValue = 1.7;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final offline = OfflineMode(monitor: false);
      String? opened, dismissed;
      final updates = AppUpdates(
        offline,
        enabled: true,
        fetch: () async => [release('1.1.0')],
        readState: () async => installed(),
        saveDismissal: (tag) async => dismissed = tag,
        openRelease: (tag) async => opened = tag,
      );
      await updates.check();
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: UpdateScope(
            updates,
            child: Scaffold(
              body: ListView(
                children: const [UpdateBanner(), UpdateSettingsTile()],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Доступна AniParser 1.1.0 Beta'), findsOneWidget);
      await t.tap(find.text('Подробнее'));
      await t.pumpAndSettle();
      expect(find.text('- Исправлены ошибки'), findsOneWidget);
      await t.ensureVisible(find.text('Скачать обновление'));
      await t.tap(find.text('Скачать обновление'));
      await t.pumpAndSettle();
      expect(opened, 'v1.1.0');
      await t.tap(find.byTooltip('Скрыть это обновление'));
      await t.pumpAndSettle();
      expect(dismissed, 'v1.1.0');
      expect(find.text('Доступна AniParser 1.1.0 Beta'), findsNothing);
      await t.tap(find.text('Обновления'));
      await t.pumpAndSettle();
      expect(find.text('Доступно обновление'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      updates.dispose();
      offline.dispose();
    },
  );
}
