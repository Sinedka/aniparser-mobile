import 'dart:convert';

import 'package:aniparser_mobile/features/anime/episode_alerts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Switching players resets the dub and sends only the selected filter to Core',
    (t) async {
      final saved = <Map>[];
      const ipc = MethodChannel('aniparser/ipc');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, (
        call,
      ) async {
        if (call.method == 'episodeAlerts') return <String>[];
        saved.add(jsonDecode(call.arguments));
        return true;
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EpisodeAlertButton(
              id: 42,
              title: 'Небо',
              sources: [
                for (final (player, dub, number) in [
                  ('A', 'Один', '3'),
                  ('B', 'Два', '2'),
                ])
                  {
                    'name': player,
                    'dubbers': [
                      {
                        'name': dub,
                        'episodes': [
                          {'number': number},
                        ],
                      },
                    ],
                  },
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      final bell = find.byTooltip('Уведомления об аниме');
      await tap(bell);
      await tap(find.text('В выбранной озвучке'));
      await tap(find.text('A').last);
      await tap(find.text('B').last);
      expect(find.text('Два'), findsOneWidget);
      await tap(find.text('Сохранить'));
      expect(saved.single, {
        'id': 42,
        'enabled': true,
        'title': 'Небо',
        'player': 'B',
        'dub': 'Два',
      });
      await tap(bell);
      await tap(find.text('Новая серия'));
      await tap(find.text('Сохранить'));
      expect(saved.last.containsKey('seen'), false);
      expect(saved.last.containsKey('player'), false);
      await tap(bell);
      await tap(find.text('Не уведомлять'));
      await tap(find.text('Сохранить'));
      expect(saved.last['enabled'], false);
    },
  );
}
