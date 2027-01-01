import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import 'friends_page.dart';
import '../anime/episode_alerts.dart';

class NotificationScope extends InheritedNotifier<ValueNotifier<int>> {
  const NotificationScope({
    super.key,
    required super.notifier,
    required super.child,
  });
}

class NotificationBell extends StatelessWidget {
  const NotificationBell(this.core, {super.key});
  final CoreCall core;

  @override
  Widget build(BuildContext context) {
    final count =
        context
            .dependOnInheritedWidgetOfExactType<NotificationScope>()
            ?.notifier
            ?.value ??
        0;
    final color = Theme.of(context).colorScheme.primary;
    return IconButton(
      tooltip: count > 0 ? 'Уведомления · новых $count' : 'Уведомления',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/notifications'),
          builder: (_) => NotificationsPage(core),
        ),
      ),
      icon: Badge(
        isLabelVisible: count > 0,
        smallSize: 9,
        backgroundColor: color,
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage(this.core, {super.key});
  final CoreCall core;
  @override
  State<NotificationsPage> createState() => _NotificationsState();
}

class _NotificationsState extends State<NotificationsPage> {
  List<RecordData> items = [];
  List<RecordData> subscriptions = [];
  bool busy = false;
  bool _loadingSubscriptions = false;
  bool _subscriptionFailure = false;
  String? error;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
        load();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshSubscriptions() async {
    if (_loadingSubscriptions) return;
    _loadingSubscriptions = true;
    try {
      final result = await episodeAlerts();
      if (mounted)
        setState(() {
          subscriptions = result;
          _subscriptionFailure = false;
        });
    } catch (_) {
      if (mounted) setState(() => _subscriptionFailure = true);
    } finally {
      _loadingSubscriptions = false;
    }
  }

  Future<void> load([String action = 'inbox', int? seq]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (action == 'inbox') unawaited(_refreshSubscriptions());
      final result = await widget.core('friends', {
        'action': action,
        if (seq != null) 'seq': seq,
      });
      if (!mounted) return;
      items = rows(result['notifications']);
    } catch (e) {
      if (!mounted) return;
      if (e is CoreFailure && (e.status == 401 || e.status == 403)) {
        items = [];
        error = 'Войдите в аккаунт, чтобы получать уведомления от друзей.';
      } else {
        error = failureMessage(
          e,
          'Не удалось обновить уведомления. Проверьте подключение.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(RecordData item) async {
    if (item['unread'] == true) {
      await load('read', item['seq']);
      if (!mounted ||
          error != null ||
          !items.any((n) => n['seq'] == item['seq']))
        return;
    }
    if (item['kind'] == 'recommend' || item['kind'] == 'thanks') {
      await Navigator.pushNamed(context, '/anime/${item["anime_id"]}');
    } else {
      final section = switch (item['kind']) {
        'request' => 1,
        _ => 0,
      };
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => FriendsPage(
            widget.core,
            initialSection: section,
            focusRelation: item['relation'],
          ),
        ),
      );
    }
    if (mounted) await load();
  }

  Widget tile(RecordData item) {
    final unread = item['unread'] == true;
    final (icon, label) = switch (item['kind']) {
      'request' => (Icons.person_add_alt_1_outlined, 'Новая заявка в друзья'),
      'accepted' => (Icons.people_outline, 'Теперь вы друзья'),
      'recommend' => (Icons.play_circle_outline, 'Вам советуют аниме'),
      _ => (Icons.favorite_border, 'Вам сказали спасибо'),
    };
    final date = DateTime.fromMillisecondsSinceEpoch(item['created'] * 1000);
    final locale = MaterialLocalizations.of(context);
    String two(int value) => value.toString().padLeft(2, '0');
    final time =
        '${two(date.day)}.${two(date.month)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Icon(
          icon,
          color: unread ? accent : theme.colorScheme.onSurfaceVariant,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${item["display_name"]} · @${item["username"]}'),
            if (item['title'] != '')
              Text(
                '«${item["title"]}»',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 5),
            Text(
              time,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        trailing: unread
            ? Icon(Icons.circle, size: 9, color: accent, semanticLabel: 'Новое')
            : const Icon(Icons.chevron_right, size: 18),
        onTap: busy ? null : () => open(item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 4,
      title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Уведомления')),
      actions: [
        if (Platform.isAndroid)
          IconButton(
            tooltip: 'Уведомления Android',
            onPressed: () async {
              try {
                await const MethodChannel('aniparser/ipc')
                    .invokeMethod<void>('friendAlertSettings');
              } catch (_) {
                if (mounted)
                  setState(
                    () => error =
                        'Откройте настройки уведомлений AniParser в Android.',
                  );
              }
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        IconButton(
          tooltip: 'Обновить',
          onPressed: busy ? null : () => load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: () => load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (_subscriptionFailure)
              const Text('Не удалось обновить подписки на серии.'),
            if (subscriptions.isNotEmpty) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Новые серии'),
                trailing: IconButton(
                  tooltip: 'Настройки новых серий',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () =>
                      const MethodChannel('aniparser/ipc')
                          .invokeMethod<void>('episodeAlertSettings'),
                ),
              ),
              for (final sub in subscriptions)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text(sub['title']),
                    subtitle: Text(
                      sub['latest'] ??
                          (sub['dub'] == null
                              ? 'Любая озвучка'
                              : '${sub["dub"]} · ${sub["player"]}'),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.pushNamed(context, '/anime/${sub["id"]}');
                      if (mounted) await load();
                    },
                  ),
                ),
              const Divider(),
              const Text('Друзья'),
            ],
            if (error != null ||
                items.isEmpty && !busy && subscriptions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 48,
                  horizontal: 12,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 44,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      error ?? 'Уведомлений пока нет',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (error == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Здесь появятся заявки в друзья, рекомендации и благодарности.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            if (items.any((n) => n['unread'] == true))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => load('read_all', items.first['seq']),
                  icon: const Icon(Icons.done_all),
                  label: const Text('Прочитать все'),
                ),
              ),
            for (final item in items) tile(item),
          ],
        ),
      ),
    ),
  );
}
