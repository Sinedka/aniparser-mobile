import 'package:aniparser_core/policy.dart';
import 'package:aniparser_core/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map queue(String action, Map<String, dynamic> args) =>
      decide<Map>('queue', {'action': action, ...args});
  test(
    'Core queue preserves completed and cancelled files, retries and priority',
    () {
      final job = {
        'files': ['done', null, null, null, null],
        'cancelled': {'1': true},
        'paused': {'3': true},
        'retry_times': {'2': 200, '3': 300},
        'sequential': true,
        'running': 2,
      };
      final changed = queue('command', {
        'job': job,
        'command': {
          'action': 'next',
          'indices': [0, 1, 3],
          'order': 1234567890123456,
        },
      });
      expect(changed['priority'], {'3': 1234567890123456});
      expect(changed['retry_times'], {'2': 200});
      final plan = queue('plan', {
        'jobs': [
          {
            'files': [null],
          },
          changed,
        ],
        'active': 6,
        'now': 100,
      });
      expect(plan['slots'], 2);
      expect(plan['ordered'], 1);
      expect(plan['groups'], [
        {
          'index': 1,
          'indices': [3, 4],
        },
        {
          'index': 0,
          'indices': [0],
        },
      ]);
      expect(
        queue('lead', {
          'job': changed,
          'running': [4, 3],
        })['lead'],
        3,
      );
      expect(
        queue('lead', {
          'job': {...changed, 'lead': 4},
          'running': [4, 3],
        })['lead'],
        4,
      );
      expect(
        () => queue('command', {
          'job': job,
          'command': {'action': 'unknown'},
        }),
        throwsFormatException,
      );
    },
  );

  test('Core limits retries and expires offline jobs after 15 minutes', () {
    for (var i = 0; i < 4; i++) {
      final result = queue('failure', {
        'now': 100,
        'online': true,
        'count': i,
        'retryable': true,
      });
      if (i < 3) {
        expect(result['retry'], 100 + (5000 << i));
      } else {
        expect(result['failed'], true);
      }
    }
    final job = {
      'files': [null],
      'offline_since': 10,
    };
    expect(
      queue('summary', {'online': false, 'job': job, 'now': 900010})['state'],
      'waiting',
    );
    expect(
      queue('summary', {'online': false, 'job': job, 'now': 900011})['state'],
      'failed',
    );
    expect(
      queue('summary', {'online': true, 'job': job, 'now': 900011})['state'],
      'queued',
    );
  });

  test(
    'Core groups a local day in chronological order with missing dates last',
    () {
      final t = DateTime(2026, 1, 5, 12).millisecondsSinceEpoch ~/ 1000;
      final items = groupSchedule([
        for (final time in [null, t + 1, t, t + 86400])
          {
            'episodes': {'next_date': time},
          },
      ]);
      expect(items.map((e) => e.item['episodes']['next_date']), [
        t,
        t + 1,
        t + 86400,
        null,
      ]);
      expect(items.map((e) => e.header), [true, false, true, true]);
    },
  );

  test('Core plans avatar crop and suppresses duplicate notifications', () {
    final plan = decide<Map>('avatar', {'width': 1000, 'height': 500});
    expect(
      [plan['x'], plan['y'], plan['side'], plan['size']],
      [250, 0, 500, 256],
    );
    final input = {
      'items': [
        {
          'unread': true,
          'seq': 11,
          'kind': 'request',
          'display_name': 'Юля 🌻',
        },
      ],
      'latest': 11,
      'shown': 11,
      'count': 1,
      'active': true,
    };
    expect(decide<Map>('alerts', input)['show'], false);
    final fresh = decide<Map>('alerts', {...input, 'latest': 10});
    expect(fresh['show'], true);
    expect(fresh['lines'], ['Заявка в друзья от Юля 🌻']);
  });
}
