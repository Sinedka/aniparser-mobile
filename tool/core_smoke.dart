import 'dart:io';
import '../lib/core.dart';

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
  print('FFI hello, history and progress writes passed');
  if (!args.contains('--live')) return;
  final feed = await callCore('feed', {}) as List;
  print('Schedule: ${feed.length}');
  for (final item in feed.take(6)) {
    final id = item['anime_id'];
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
