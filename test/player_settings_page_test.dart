import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/features/player/player_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Android player preferences migrate only before the core has saved settings',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const legacy = MethodChannel('aniparser/player_settings');
      const nativeBuffer = MethodChannel('aniparser/player_buffer');
      messenger.setMockMethodCallHandler(
        legacy,
        (_) async => {
          'autoNext': false,
          'opening': 'manual',
          'seekSeconds': 15,
        },
      );
      messenger.setMockMethodCallHandler(nativeBuffer, (_) async => 90);
      addTearDown(() {
        messenger.setMockMethodCallHandler(legacy, null);
        messenger.setMockMethodCallHandler(nativeBuffer, null);
      });
      Map<String, dynamic>? saved;
      var imports = 0;
      Future<dynamic> core(String method, Map<String, dynamic> args) async {
        if (method == 'updateAppSettings') {
          expect(args['if_unset'], isTrue);
          saved = args['settings']['player'] as Map<String, dynamic>;
          imports++;
        }
        return {
          'stored': saved != null,
          'settings': {'player': saved},
        };
      }

      final imported = await PlayerPreferences.read(core);
      expect(imported.autoNext, isFalse);
      expect(imported.opening, OpeningSkipMode.manual);
      expect(imported.seekSeconds, 15);
      expect(imported.bufferSeconds, 90);

      saved!['bufferSeconds'] = 120;
      expect((await PlayerPreferences.read(core)).bufferSeconds, 120);
      expect(imports, 1);
    },
  );

  testWidgets(
    'General settings open the player preferences and save to the core',
    (tester) async {
      final saved = <String, Object?>{
        'autoNext': true,
        'opening': 'automatic',
        'seekSeconds': 10,
        'bufferSeconds': 50,
      };
      final patches = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        AniParser(
          core: (method, args) async {
            if (method == 'updateAppSettings') {
              final patch = args['settings']['player'] as Map<String, dynamic>;
              patches.add(patch);
              saved.addAll(patch);
            }
            if (method == 'appSettings' || method == 'updateAppSettings') {
              return {
                'stored': true,
                'settings': {'player': Map.of(saved)},
              };
            }
            return [];
          },
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/settings');
      await tester.pumpAndSettle();
      expect(find.text('О приложении'), findsOneWidget);

      Future<void> openPlayerSettings() async {
        await tester.tap(find.text('Настройки плеера'));
        await tester.pumpAndSettle();
      }

      await openPlayerSettings();
      final autoNext = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(autoNext).value, isTrue);
      await tester.tap(autoNext);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Пропуск опенинга'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Только по кнопке'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Перемотка двойным тапом'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 с'));
      await tester.pumpAndSettle();
      expect(patches, [
        {'autoNext': false},
        {'opening': 'manual'},
        {'seekSeconds': 30},
      ]);

      final slider = find.byType(Slider);
      tester.widget<Slider>(slider).onChanged!(90);
      await tester.pumpAndSettle();
      expect(find.text('До 90 с'), findsOneWidget);
      expect(saved['bufferSeconds'], 50);
      tester.widget<Slider>(slider).onChangeEnd!(90);
      await tester.pumpAndSettle();
      expect(saved['bufferSeconds'], 90);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await openPlayerSettings();
      expect(tester.widget<SwitchListTile>(autoNext).value, isFalse);
      expect(find.text('Только по кнопке'), findsOneWidget);
      expect(find.text('30 с'), findsOneWidget);
      expect(tester.widget<Slider>(slider).value, 90);
    },
  );
}
