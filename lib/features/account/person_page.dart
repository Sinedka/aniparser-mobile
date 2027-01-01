import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../lists/lists_page.dart';
import '../lists/list_api.dart';
import '../../core/failure_message.dart';
import '../../shared/widgets/anime_summary_card.dart';
import '../../shared/widgets/page_header.dart';
import '../library/collections.dart';
import 'profile_editor.dart';

const profileSections = {
  'favorites': Icons.favorite_border_rounded,
  'watching': Icons.play_circle_outline,
  'planned': Icons.bookmark_border,
  'completed': Icons.done_all,
  'dropped': Icons.stop_circle_outlined,
  'history': Icons.history,
};

class PersonPage extends StatefulWidget {
  const PersonPage(this.core, this.profileId, {super.key});
  final CoreCall core;
  final String profileId;

  @override
  State<PersonPage> createState() => _PersonState();
}

class _PersonState extends State<PersonPage> {
  RecordData? person;
  bool busy = false;
  String? error;
  Timer? timer;
  bool signedOut = false;

  @override
  void initState() {
    super.initState();
    run();
    timer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
        run();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> run([String action = 'profile']) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.core('friends', {
        'action': action,
        'profile_id': widget.profileId,
        if (action == 'heart') 'liked': person!['liked'] != true,
        if (['remove', 'accept', 'decline', 'cancel'].contains(action))
          'relation': person!['relation'],
      }) as RecordData;
      if (!mounted) return;
      if (action == 'profile') {
        signedOut = false;
        person = result;
      } else if (action == 'heart') {
        person = {
          ...?person,
          'hearts': result['hearts'],
          'liked': result['liked'],
        };
      } else {
        person = null;
        person = await widget.core('friends', {
          'action': 'profile',
          'profile_id': widget.profileId,
        }) as RecordData;
      }
    } catch (e) {
      signedOut = e is CoreFailure && e.status == 401;
      if (action == 'profile' || signedOut) person = null;
      error = switch (e is CoreFailure ? e.status : null) {
        404 => 'Профиль недоступен или заявка уже изменилась.',
        409 => 'Заявка уже отправлена или вы уже друзья.',
        401 => 'Войдите в аккаунт, чтобы открыть профиль.',
        410 => 'Профиль больше недоступен.',
        412 => 'Сначала заполните свой профиль.',
        422 => 'Достигнут лимит друзей и заявок.',
        _ => 'Не удалось обновить профиль. Проверьте подключение.',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить из друзей?'),
        content: const Text(
          'Общие рекомендации исчезнут. Списки и активность с доступом только для друзей станут недоступны.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) await run('remove');
  }

  Widget relationship(String state) => switch (state) {
    'friend' => OutlinedButton.icon(
      onPressed: busy ? null : remove,
      icon: const Icon(Icons.person_remove_outlined),
      label: const Text('Удалить из друзей'),
    ),
    'incoming' => Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        FilledButton(
          onPressed: busy ? null : () => run('accept'),
          child: const Text('Принять заявку'),
        ),
        TextButton(
          onPressed: busy ? null : () => run('decline'),
          child: const Text('Отклонить'),
        ),
      ],
    ),
    'outgoing' => OutlinedButton(
      onPressed: busy ? null : () => run('cancel'),
      child: const Text('Отменить заявку'),
    ),
    _ => FilledButton.icon(
      onPressed: busy ? null : () => run('request_profile'),
      icon: const Icon(Icons.person_add_alt_1),
      label: const Text('Добавить в друзья'),
    ),
  };

  Widget activity(RecordData? current) {
    final id = current?['anime_id'] as int? ?? 0;
    final online = current != null;
    final title = current?['title'] as String? ?? '';
    return Card(
      child: ListTile(
        leading: Icon(
          id > 0 ? Icons.play_circle_fill : Icons.circle,
          size: id > 0 ? 30 : 14,
          color: online
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).disabledColor,
        ),
        title: Text(
          id > 0
              ? 'Сейчас смотрит'
              : online
              ? 'В сети'
              : 'Не в сети',
        ),
        subtitle: id > 0 ? Text(title.isEmpty ? 'Аниме №$id' : title) : null,
        trailing: id > 0 ? const Icon(Icons.chevron_right) : null,
        onTap: id > 0 ? () => Navigator.pushNamed(context, '/anime/$id') : null,
      ),
    );
  }

  Future<void> openList(String key) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _PersonList(widget.core, widget.profileId, key),
      ),
    );
    if (mounted) await run();
  }

  @override
  Widget build(BuildContext context) {
    final p = person;
    final theme = Theme.of(context);
    final lists = p?['lists'] as RecordData? ?? {};
    final liked = p?['liked'] == true;
    return Scaffold(
      appBar: const PageHeader('Профиль'),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: run,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (busy && p == null) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!, textAlign: TextAlign.center),
                TextButton(
                  onPressed: busy
                      ? null
                      : signedOut
                      ? () async {
                          await Navigator.pushNamed(context, '/account');
                          if (mounted) await run();
                        }
                      : run,
                  child: Text(signedOut ? 'Войти' : 'Обновить'),
                ),
              ],
              if (p != null) ...[
                Center(
                  child: profileAvatar(context, p['avatar'] ?? '', radius: 44),
                ),
                const SizedBox(height: 12),
                Text(
                  p['display_name'],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '@${p["username"]}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (p['bio'] case final String bio when bio.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(bio, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (p['mine'] != true) relationship(p['state']),
                    Tooltip(
                      message: liked ? 'Убрать сердечко' : 'Поставить сердечко',
                      child: OutlinedButton.icon(
                        onPressed: busy || p['mine'] == true
                            ? null
                            : () => run('heart'),
                        icon: Icon(
                          liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: const Color(0xfff43f5e),
                        ),
                        label: Text('${p["hearts"]}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (p.containsKey('activity'))
                  activity(p['activity'])
                else if (p['state'] == 'friend')
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.lock_outline),
                      title: Text('Статус скрыт'),
                    ),
                  ),
                const SizedBox(height: 18),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.emoji_events_outlined),
                    title: const Text('Топы и списки автора'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showListPage<void>(
                      context,
                      ListsPage(widget.core, author: widget.profileId),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Списки аниме', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (lists.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.lock_outline),
                      title: Text('Нет доступных списков'),
                    ),
                  ),
                if (lists.isNotEmpty)
                  Card(
                    child: Column(
                      children: [
                        for (final item in profileSections.entries)
                          if (lists.containsKey(item.key))
                            ListTile(
                              onTap: () => openList(item.key),
                              leading: Icon(item.value),
                              title: Text(groups[item.key]!),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${lists[item.key]}'),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonList extends StatefulWidget {
  const _PersonList(this.core, this.profileId, this.section);
  final CoreCall core;
  final String profileId, section;
  @override
  State<_PersonList> createState() => _PersonListState();
}

class _PersonListState extends State<_PersonList> {
  final ids = <int>[];
  int? next;
  bool busy = false;
  String? error;
  final details = <int, Future<RecordData>>{};

  // Keep only card metadata, never another screen's playback state or streams.
  Future<RecordData> summary(int id) async {
    final card = await widget.core('details', {'id': id}) as RecordData;
    return {
      'anime_id': id,
      for (final key in [
        'title',
        'poster',
        'type',
        'year',
        'anime_status',
        'rating',
        'views',
      ])
        if (card.containsKey(key)) key: card[key],
    };
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await widget.core('friends', {
        'action': 'profile_list',
        'profile_id': widget.profileId,
        'section': widget.section,
        if (more) 'before': next,
      });
      if (!more) {
        ids.clear();
        details.clear();
      }
      ids.addAll(
        (data['ids'] as List).cast<int>().where((id) => !ids.contains(id)),
      );
      next = data['next'];
    } catch (e) {
      ids.clear();
      details.clear();
      next = null;
      error = e is CoreFailure && (e.status == 403 || e.status == 404)
          ? 'Список больше недоступен.'
          : 'Не удалось загрузить список.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PageHeader(groups[widget.section]!),
    body: SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 12),
          itemCount: ids.length + 1,
          itemBuilder: (context, index) {
            if (index == ids.length) {
              if (busy) return const LinearProgressIndicator();
              if (error != null)
                return Column(
                  children: [
                    Text(error!),
                    TextButton(onPressed: load, child: const Text('Обновить')),
                  ],
                );
              if (ids.isEmpty)
                return const Center(child: Text('Список пока пуст'));
              if (next != null)
                return TextButton(
                  onPressed: () => load(more: true),
                  child: const Text('Показать ещё'),
                );
              return const SizedBox.shrink();
            }
            final id = ids[index];
            return FutureBuilder<RecordData>(
              key: ValueKey(id),
              future: details.putIfAbsent(id, () => summary(id)),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done)
                  return const SizedBox(
                    height: 140,
                    child: Center(child: CircularProgressIndicator()),
                  );
                final item = snapshot.data ?? <String, dynamic>{'anime_id': id};
                return AnimeSummaryCard(
                  item,
                  onTap: () => Navigator.pushNamed(context, '/anime/$id'),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}
