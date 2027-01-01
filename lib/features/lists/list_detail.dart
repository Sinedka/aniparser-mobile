import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import 'list_api.dart';
import 'list_author.dart';
import 'list_anime_card.dart';
import 'list_editor.dart';

class ListDetail extends StatefulWidget {
  const ListDetail(this.core, this.keyText, {super.key, this.initial});
  final String keyText;
  final CoreCall core;
  final RecordData? initial;
  @override
  State<ListDetail> createState() => _DetailState();
}

class _DetailState extends State<ListDetail> {
  late RecordData? data = widget.initial;
  String? error;
  bool busy = false;
  final cards = <int, Future<RecordData>>{};

  Future<RecordData> loadCard(int id) async {
    final anime = await widget.core('details', {'id': id}) as RecordData;
    return {
      for (final field in [
        'title',
        'poster',
        'description',
        'type',
        'year',
        'rating',
        'genres',
      ])
        if (anime.containsKey(field)) field: anime[field],
    };
  }

  String get id => widget.keyText.split('.').first;
  String get code =>
      data?['code'] ??
      (widget.keyText.contains('.') ? widget.keyText.split('.').last : '');
  @override
  void initState() {
    super.initState();
    if (data == null) run();
  }

  Future<void> run([String action = 'get', int? vote]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await listCall(widget.core, action, {
        'list_id': id,
        'code': code,
        if (vote != null) 'vote': vote,
        if (action == 'delete') 'revision': data!['list']['revision'],
      });
      if (action != 'get') listRevision.value++;
      if (!mounted) return;
      if (action == 'delete') {
        Navigator.pop(context);
        return;
      }
      if (action == 'get') cards.clear();
      data = result;
    } catch (e) {
      if (!mounted) return;
      if (action == 'get' || (e is CoreFailure && e.status == 404)) data = null;
      error = listError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit() async {
    final updated = await showListPage<RecordData>(
      context,
      ListEditor(widget.core, data: data),
    );
    if (mounted && updated != null)
      setState(() {
        data = updated;
        error = null;
      });
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить подборку?'),
        content: const Text(
          'Описания и оценки будут удалены без возможности восстановления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (mounted && ok == true) await run('delete');
  }

  Future<void> share(RecordData list) async {
    final url = '$listBase$id${list["audience"] == "link" ? ".$code" : ""}';
    final send = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (list['audience'] == 'friends')
              const ListTile(
                title: Text('Ссылку смогут открыть только друзья автора'),
              ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Поделиться'),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Скопировать ссылку'),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (send == null) return;
    if (send) {
      try {
        await const MethodChannel('aniparser/ipc')
            .invokeMethod('shareListLink', url);
        return;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Ссылка скопирована')));
  }

  @override
  Widget build(BuildContext context) {
    final RecordData? list = data?['list'];
    final top = list?['kind'] == 'top', mine = list?['mine'] == true;
    final items = rows(data?['items'] ?? []);
    final theme = Theme.of(context);
    Widget vote(int value) {
      final selected = data?['vote'] == value;
      return IconButton(
        tooltip: selected
            ? 'Снять голос'
            : value == 1
            ? 'Голос за'
            : 'Голос против',
        onPressed: busy ? null : () => run('vote', selected ? 0 : value),
        color: selected ? theme.colorScheme.primary : null,
        icon: Icon(
          value == 1
              ? (selected
                    ? Icons.arrow_circle_up
                    : Icons.arrow_circle_up_outlined)
              : (selected
                    ? Icons.arrow_circle_down
                    : Icons.arrow_circle_down_outlined),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          list == null
              ? 'Подборка'
              : top
              ? 'Топ'
              : 'Список',
        ),
        actions: [
          if (list != null && list['audience'] != 'none')
            IconButton(
              tooltip: 'Поделиться',
              onPressed: busy ? null : () => share(list),
              icon: const Icon(Icons.share_outlined),
            ),
          if (mine) ...[
            IconButton(
              tooltip: 'Редактировать',
              onPressed: busy ? null : edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Удалить',
              onPressed: busy ? null : remove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: run,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!),
                TextButton(onPressed: run, child: const Text('Обновить')),
              ],
              if (list != null) ...[
                Text(
                  list['title'],
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ListAuthor(widget.core, list),
                if (list['description'] != '')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(list['description']),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Аниме · ${items.length}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (top)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Row(
                          children: [
                            vote(1),
                            Text(
                              '${list["score"]}',
                              style: theme.textTheme.titleMedium,
                            ),
                            vote(-1),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty) const Text('Пока нет аниме'),
                for (final (index, item) in items.indexed)
                  Builder(
                    key: ValueKey(item['anime_id']),
                    builder: (_) => ListAnimeCard(
                      item,
                      cards.putIfAbsent(
                        item['anime_id'],
                        () => loadCard(item['anime_id']),
                      ),
                      rank: top ? index + 1 : null,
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
