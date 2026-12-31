import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import 'profile_editor.dart';
import 'person_page.dart';

String? inviteCode(String raw) {
  final value = raw.trim();
  return RegExp(r'^(?:https://aniparser\.site/invite/#)?([A-Z2-7]{26})$')
      .firstMatch(value)
      ?.group(1);
}

String _error(Object e, String action) =>
    switch (e is CoreFailure ? e.status : null) {
      401 || 403 => 'Войдите в аккаунт, чтобы пользоваться разделом «Друзья».',
      404 => 'Данные изменились. Обновите список.',
      409 =>
        action == 'recommend'
            ? 'Вы уже советовали это аниме.'
            : 'Вы уже друзья или заявка отправлена.',
      410 => 'Ссылка больше не действует. Попросите новую.',
      412 => 'Укажите имя и @username в профиле.',
      422 =>
        action == 'recommend'
            ? 'Сначала уберите одну из отправленных рекомендаций.'
            : 'Достигнут лимит в 100 друзей и заявок.',
      429 => 'Подождите немного и повторите попытку.',
      400 when action == 'preview' || action == 'request' =>
        'Проверьте ссылку. Добавить себя нельзя.',
      _ => 'Не удалось связаться с сервисом. Проверьте подключение.',
    };

Future<void> recommendAnime(
  BuildContext context,
  CoreCall core,
  int id,
  String title,
) async {
  try {
    final data = await core('friends', {'action': 'list'});
    if (!context.mounted) return;
    final friends = rows(data['people'])
        .where((p) => p['state'] == 'friend')
        .toList();
    final person = await showModalBottomSheet<RecordData>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              'Посоветовать другу',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            if (friends.isEmpty)
              const Text('Добавьте друзей в разделе «Аккаунт → Друзья».'),
            for (final p in friends)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(p['display_name']),
                subtitle: Text('@${p['username']}'),
                trailing: const Icon(Icons.send_outlined),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (person == null || !context.mounted) return;
    await core('friends', {
      'action': 'recommend',
      'relation': person['relation'],
      'anime_id': id,
      'title': title.replaceAll(RegExp(r'\s+'), ' ').trim(),
    });
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Отправлено @${person['username']}')),
      );
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_error(e, 'recommend'))));
  }
}

class FriendsPage extends StatefulWidget {
  const FriendsPage(
    this.core, {
    super.key,
    this.invite,
    this.initialSection = 0,
    this.focusRelation,
  });
  final int initialSection;
  final String? focusRelation;
  final CoreCall core;
  final String? invite;
  @override
  State<FriendsPage> createState() => _FriendsState();
}

class _FriendsState extends State<FriendsPage> {
  List<RecordData> people = [], suggestions = [];
  String? url, error;
  int? hearts;
  bool reusable = false;
  bool busy = false, activeLink = false;
  late int section = widget.initialSection;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    unawaited(start());
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!busy &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
        run('list');
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> start() async {
    await run('list');
    if (mounted && widget.invite != null) await preview(widget.invite!);
  }

  Future<RecordData> call(String action, [RecordData body = const {}]) async =>
      await widget.core('friends', {'action': action, ...body}) as RecordData;
  Future<void> run(
    String action, {
    RecordData body = const {},
    String? success,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (action != 'list') {
        final result = await call(action, body);
        if (!mounted) return;
        if (action == 'create_shared') {
          url = result['url'];
          activeLink = reusable = true;
        }
        if (action == 'revoke') {
          url = null;
          activeLink = reusable = false;
        }
        if (action == 'request') section = 1;
        if (success != null)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(success)));
      }
      final result = await call('list_shared');
      if (!mounted) return;
      hearts = result['hearts'];
      people = rows(result['people']);
      suggestions = rows(result['suggestions']);
      if (widget.focusRelation != null) {
        final index = people.indexWhere(
          (row) => row['relation'] == widget.focusRelation,
        );
        if (index > 0) {
          people = [...people];
          people.insert(0, people.removeAt(index));
        }
      }
      reusable = result['reusable'] == true;
      activeLink = reusable || (result['expires'] ?? 0) > 0;
      final shared = result['url'] as String?;
      url = reusable && shared != null && inviteCode(shared) != null
          ? shared
          : null;
    } catch (e) {
      if (!mounted) return;
      if (e is CoreFailure && e.status == 401) {
        people = [];
        suggestions = [];
        url = null;
        activeLink = false;
      }
      error = _error(e, action);
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
  }

  Future<bool> confirm(String question, String button, {String? text}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(question),
          content: text == null ? null : Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> openPerson(String id, {String? invite}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PersonPage(widget.core, id, invite: invite),
      ),
    );
    if (mounted) await run('list');
  }

  Future<void> preview(String code) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    RecordData p;
    try {
      p = await call('preview', {'code': code});
    } catch (e) {
      if (mounted) error = _error(e, 'preview');
      return;
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
    if (!mounted) return;
    final yes = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Приглашение в друзья'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            profileAvatar(ctx, p['avatar'] ?? ''),
            const SizedBox(height: 12),
            Text(p['display_name'], style: Theme.of(ctx).textTheme.titleMedium),
            Text('@${p['username']}'),
            if (p['profile_id'] is String)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'profile'),
                child: const Text('Открыть профиль'),
              ),
            const SizedBox(height: 16),
            const Text(
              'После подтверждения друг увидит списки и активность, открытые для друзей.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'send'),
            child: const Text('Отправить заявку'),
          ),
        ],
      ),
    );
    if (yes == 'profile' && mounted)
      await openPerson(p['profile_id'], invite: code);
    if (yes == 'send' && mounted)
      await run('request', body: {'code': code}, success: 'Заявка отправлена');
  }

  Future<void> enter() async {
    String? parsed;
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: const Text('Ввести ссылку'),
          content: TextField(
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (v) => update(() => parsed = inviteCode(v)),
            decoration: const InputDecoration(labelText: 'Ссылка или код'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: parsed == null
                  ? null
                  : () => Navigator.pop(ctx, parsed),
              child: const Text('Посмотреть'),
            ),
          ],
        ),
      ),
    );
    if (code != null && mounted) await preview(code);
  }

  Future<void> create() async {
    if (activeLink &&
        !await confirm(
          'Заменить ссылку?',
          'Заменить',
          text: 'Предыдущая ссылка сразу перестанет работать.',
        ))
      return;
    if (mounted)
      await run(
        'create_shared',
        success: activeLink ? 'Ссылка заменена' : 'Ссылка создана',
      );
  }

  Future<void> copy() async {
    if (url == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: url!));
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Ссылка скопирована')));
    } catch (_) {
      if (mounted) setState(() => error = 'Не удалось скопировать ссылку.');
    }
  }

  Future<void> share() async {
    if (url == null) return;
    try {
      await const MethodChannel('aniparser/ipc')
          .invokeMethod('shareFriendLink', url);
    } catch (_) {
      if (mounted) await copy();
    }
  }

  Widget invites() => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Пригласить друга',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            activeLink && !reusable
                ? 'Старая ссылка одноразовая. Замените её, чтобы приглашать нескольких друзей без ограничения по времени.'
                : 'Одну ссылку можно отправить нескольким людям. Она действует, пока вы её не замените или не отзовёте. Каждую заявку вы подтверждаете отдельно.',
          ),
          if (reusable && url == null)
            const Text('Не удалось восстановить ссылку. Её можно заменить.'),
          const SizedBox(height: 14),
          if (url != null) ...[
            FilledButton.icon(
              onPressed: busy ? null : share,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Поделиться ссылкой'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : copy,
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Скопировать'),
            ),
            TextButton.icon(
              onPressed: busy ? null : create,
              icon: const Icon(Icons.autorenew),
              label: const Text('Заменить ссылку'),
            ),
          ] else
            FilledButton.icon(
              onPressed: busy ? null : create,
              icon: const Icon(Icons.add_link),
              label: Text(activeLink ? 'Заменить ссылку' : 'Создать ссылку'),
            ),
          if (activeLink)
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm('Отозвать ссылку?', 'Отозвать') &&
                          mounted)
                        await run('revoke');
                    },
              child: const Text('Отозвать ссылку'),
            ),
          TextButton(
            onPressed: busy ? null : enter,
            child: const Text('Ввести ссылку'),
          ),
        ],
      ),
    ),
  );
  Widget person(RecordData p) {
    final state = p['state'], name = p['display_name'] as String;
    Future<void> change(String action) async {
      if (action == 'remove' &&
          !await confirm(
            'Удалить из друзей?',
            'Удалить',
            text:
                'Вы и @${p['username']} больше не сможете обмениваться рекомендациями. Общие рекомендации исчезнут.',
          ))
        return;
      if (mounted)
        await run(
          action,
          body: {'relation': p['relation']},
          success: action == 'accept' ? 'Теперь вы друзья' : null,
        );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          ListTile(
            onTap: busy || p['profile_id'] == null
                ? null
                : () => openPerson(p['profile_id']),
            leading: CircleAvatar(
              child: Text(name.characters.first.toUpperCase()),
            ),
            title: Text(name),
            subtitle: Text('@${p['username']}'),
            trailing: p['profile_id'] != null
                ? const Icon(Icons.chevron_right)
                : state == 'friend'
                ? IconButton(
                    tooltip: 'Удалить из друзей',
                    onPressed: busy ? null : () => change('remove'),
                    icon: const Icon(Icons.person_remove_outlined),
                  )
                : null,
          ),
          if (state != 'friend')
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Wrap(
                spacing: 8,
                children: [
                  if (state == 'incoming') ...[
                    FilledButton(
                      onPressed: busy ? null : () => change('accept'),
                      child: const Text('Принять'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => change('decline'),
                      child: const Text('Отклонить'),
                    ),
                  ] else
                    TextButton(
                      onPressed: busy ? null : () => change('cancel'),
                      child: const Text('Отменить заявку'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget suggestion(RecordData item) {
    final friend = people.firstWhere((p) => p['relation'] == item['relation']);
    final mine = item['mine'] == true;
    final thanks = item['thanked'] == true;
    final body = {'suggestion': item['suggestion']};
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          ListTile(
            title: Text(item['title']),
            subtitle: Text('${mine ? 'Для' : 'От'} @${friend['username']}'),
            leading: const Icon(Icons.play_circle_outline),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.pushNamed(context, "/anime/${item['anime_id']}"),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (thanks)
                Text(mine ? '♥ Вам сказали спасибо' : '♥ Вы поблагодарили')
              else if (!mine)
                TextButton.icon(
                  onPressed: busy ? null : () => run('thank', body: body),
                  icon: const Icon(Icons.favorite_border),
                  label: const Text('Спасибо'),
                ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm(
                              'Убрать рекомендацию?',
                              'Убрать',
                              text: 'Она исчезнет у вас обоих.',
                            ) &&
                            mounted)
                          await run('dismiss', body: body);
                      },
                child: const Text('Убрать'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final friends = people.where((p) => p['state'] == 'friend').toList();
    final incoming = people.where((p) => p['state'] == 'incoming').toList();
    final outgoing = people.where((p) => p['state'] == 'outgoing').toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Друзья'),
        actions: [
          if (hearts != null)
            Tooltip(
              message: 'Сердечки на вашем профиле',
              child: Row(
                children: [
                  const Icon(
                    Icons.favorite_rounded,
                    color: Color(0xfff43f5e),
                    size: 20,
                  ),
                  const SizedBox(width: 5),
                  Text('$hearts'),
                ],
              ),
            ),
          IconButton(
            tooltip: 'Обновить',
            onPressed: busy ? null : () => run('list'),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => run('list'),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(error!),
                ),
              Wrap(
                spacing: 8,
                children: [
                  for (final (i, label) in [
                    'Друзья · ${friends.length}',
                    'Заявки · ${incoming.length + outgoing.length}',
                    'Советы · ${suggestions.length}',
                  ].indexed)
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(label),
                      selected: i == section,
                      onSelected: (_) => setState(() => section = i),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (section == 0) ...[
                invites(),
                const SizedBox(height: 20),
                if (friends.isEmpty)
                  const Text(
                    'Пока нет друзей. Отправьте приглашение или откройте ссылку друга.',
                  ),
                for (final p in friends) person(p),
              ] else if (section == 1) ...[
                if (incoming.isEmpty && outgoing.isEmpty)
                  const Text('Заявок пока нет.'),
                if (incoming.isNotEmpty) const Text('Входящие'),
                for (final p in incoming) person(p),
                if (outgoing.isNotEmpty) const Text('Ожидают подтверждения'),
                for (final p in outgoing) person(p),
              ] else ...[
                const Text(
                  'Откройте карточку аниме и выберите «Посоветовать другу».',
                ),
                const SizedBox(height: 12),
                for (final item in suggestions) suggestion(item),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
