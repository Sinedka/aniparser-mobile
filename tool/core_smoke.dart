import 'dart:convert';
import 'dart:io';

import 'package:aniparser_mobile/core/native_core.dart';

Future<void> main(List<String> args) async {
  final directory = Platform.environment['ANIPARSER_DATA_DIR'];
  if (directory == null || Directory(directory).listSync().isNotEmpty) {
    throw StateError('Set ANIPARSER_DATA_DIR to an empty temporary directory');
  }
  final hello = await callCore('hello', {});
  if (hello['abi'] != 1) throw StateError('ABI mismatch');
  await callCore('change', {'id': 1, 'collection': 'history', 'add': true});
  await callCore('progress', {
    'id': 1,
    'player': 'smoke',
    'dubber': 'smoke',
    'episode': '1',
    'time': 42,
  });
  await callCore('change', {'id': 1, 'collection': 'history', 'add': false});
  for (final collection in ['favorites', 'planned', 'watching']) {
    await callCore('change', {'id': 1, 'collection': collection, 'add': true});
  }
  final stored = jsonDecode(
    await File('$directory/history.json').readAsString(),
  );
  if (stored['history'].isNotEmpty ||
      stored['favorites'].single != 1 ||
      stored['anime_states']['planned'].isNotEmpty ||
      stored['anime_states']['watched'].single != 1 ||
      stored['save_data'].single['time'] != 42) {
    throw StateError('Saved collections or progress did not round-trip');
  }
  print(
    'FFI hello, history, favorites, status replacement and durable progress passed',
  );
  if (!args.contains('--live')) return;
  final feed = await callCore('feed', {}) as List;
  print('Schedule: ${feed.length}');
  for (final item in feed.take(6)) {
    final id = item['anime_id'];
    final search = await callCore('search', {'query': item['title']}) as List;
    if (search.isEmpty) continue;
    final detail = await callCore('details', {'id': id});
    for (final player in detail['players']) {
      try {
        final ep = player['dubbers'].first['episodes'].first;
        final options =
            await callCore('streams', {'iframe': ep['iframe_url']}) as List;
        if (options.any((s) => Uri.tryParse(s['url'])?.hasAuthority == true)) {
          print(
            'Real episode resolved through ${player['name']}, ${options.length} qualities',
          );
          return;
        }
      } catch (_) {
        continue;
      }
    }
  }
  throw StateError('No playable streams resolved');
}
