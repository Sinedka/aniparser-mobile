import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/adaptive_form_dialog.dart';

import '../../core/core_api.dart';
import 'list_api.dart';
import 'list_author.dart';
import 'list_detail.dart';
import 'list_editor.dart';

class ListsPage extends StatefulWidget {
  const ListsPage(
    this.core, {
    super.key,
    this.shelf = false,
    this.mine = false,
    this.author,
    this.add,
  });
  final CoreCall core;
  final bool shelf, mine;
  final String? author;
  final RecordData? add;
  @override
  State<ListsPage> createState() => _ListsState();
}

class _ListsState extends State<ListsPage> {
  final entries = <RecordData>[];
  int? next;
  int generation = 0;
  bool loading = true, best = false;
  String? error;
  bool get feed => !widget.mine && widget.author == null;
  @override
  void initState() {
    super.initState();
    listRevision.addListener(reload);
    reload();
  }

  @override
  void dispose() {
    listRevision.removeListener(reload);
    super.dispose();
  }

  Future<void> reload() => load(0);
  Future<void> load(int offset) async {
    final seq = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await listCall(
        widget.core,
        feed
            ? 'feed'
            : widget.mine
            ? 'mine'
            : 'author',
        {
          if (widget.author != null) 'profile_id': widget.author,
          'offset': offset,
          'sort': best ? 'score' : 'new',
        },
      );
      if (!mounted || generation != seq) return;
      final lists = rows(result['lists']);
      if (offset == 0) entries.clear();
      final avatars = result['avatars'] as RecordData? ?? {};
      entries.addAll(
        lists.map(
          (entry) => <String, dynamic>{
            ...entry,
            'avatar': avatars[entry['profile_id']] ?? entry['avatar'] ?? '',
          },
        ),
      );
      next = result['next'];
    } catch (e) {
      if (!mounted || generation != seq) return;
      if (offset == 0) {
        entries.clear();
        next = null;
      }
      error = listError(e);
    } finally {
      if (mounted && generation == seq) setState(() => loading = false);
    }
  }

  Future<void> editor([RecordData? entry]) async {
    RecordData? data;
    if (entry != null) {
      try {
        data = await listCall(widget.core, 'get', {
          'list_id': entry['list_id'],
        });
        if (!mounted) return;
        final items = rows(data['items']);
        if (items.any((it) => it['anime_id'] == widget.add!['anime_id']) ||
            items.length >= 100) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                items.length >= 100
                    ? 'В подборке уже 100 аниме'
                    : 'Аниме уже в подборке',
              ),
            ),
          );
          return;
        }
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(listError(e))));
        return;
      }
    }
    final saved = await showListPage<RecordData>(
      context,
      ListEditor(widget.core, data: data, add: widget.add),
    );
    if (!mounted || saved == null) return;
    if (widget.add != null) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Аниме добавлено')));
      return;
    }
    await showListPage<void>(
      context,
      ListDetail(widget.core, saved['list']['list_id'], initial: saved),
    );
  }

  Future<void> paste() async {
    String? parsed;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AdaptiveFormDialog(
          title: 'Открыть по ссылке',
          content: LabeledFormField(
            label: 'Ссылка на подборку',
            child: TextField(
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (v) {
                final text = v.trim();
                final key = text.startsWith(listBase)
                    ? text.substring(listBase.length)
                    : text;
                update(() => parsed = listKey.hasMatch(key) ? key : null);
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: parsed == null
                  ? null
                  : () => Navigator.pop(ctx, parsed),
              child: const Text('Открыть'),
            ),
          ],
        ),
      ),
    );
    if (mounted && value != null)
      await showListPage<void>(context, ListDetail(widget.core, value));
  }

  Widget tile(RecordData item) {
    final top = item['kind'] == 'top';
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.add == null
            ? showListPage<void>(
                context,
                ListDetail(widget.core, item['list_id']),
              )
            : editor(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    top ? Icons.emoji_events_outlined : Icons.list_alt,
                    size: 19,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${top ? "Топ" : "Список"} · ${item["size"]}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (top) ...[
                    const Icon(Icons.swap_vert, size: 18),
                    Text('${item["score"]}'),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item['title'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (item['description'] != '')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    item['description'],
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (widget.shelf) const Spacer(),
              const SizedBox(height: 8),
              ListAuthor(widget.core, item, compact: true),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const title = 'Топы и списки';
    if (widget.shelf)
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              TextButton(
                onPressed: () async {
                  await showListPage<void>(context, ListsPage(widget.core));
                  if (mounted) reload();
                },
                child: const Text('Все'),
              ),
            ],
          ),
          if (entries.isNotEmpty)
            SizedBox(
              height: 98 + MediaQuery.textScalerOf(context).scale(152),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) =>
                    SizedBox(width: 258, child: tile(entries[i])),
              ),
            )
          else if (loading)
            const LinearProgressIndicator()
          else if (error != null)
            TextButton(
              onPressed: reload,
              child: const Text('Обновить подборки'),
            )
          else
            const Text('Публичных подборок пока нет'),
        ],
      );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.add != null
              ? 'Добавить в подборку'
              : widget.mine
              ? 'Мои топы и списки'
              : title,
        ),
        actions: [
          if (feed)
            IconButton(
              tooltip: 'Мои топы и списки',
              onPressed: () => showListPage<void>(
                context,
                ListsPage(widget.core, mine: true),
              ),
              icon: const Icon(Icons.person_outline),
            ),
          if (widget.add == null)
            IconButton(
              tooltip: 'Открыть по ссылке',
              onPressed: paste,
              icon: const Icon(Icons.link),
            ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.mine && error == null && !loading)
                FilledButton.icon(
                  onPressed: () => editor(),
                  icon: const Icon(Icons.add),
                  label: const Text('Создать подборку'),
                ),
              if (feed)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('По новизне')),
                    ButtonSegment(value: true, label: Text('По оценкам')),
                  ],
                  selected: {best},
                  onSelectionChanged: (v) {
                    best = v.first;
                    entries.clear();
                    next = null;
                    reload();
                  },
                ),
              if (best)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('По оценкам сортируются только топы'),
                ),
              const SizedBox(height: 14),
              if (loading) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!),
                TextButton(onPressed: reload, child: const Text('Повторить')),
              ] else if (entries.isEmpty && !loading)
                const Text('Здесь пока нет подборок'),
              for (final entry in entries) tile(entry),
              if (next != null && !loading)
                TextButton(
                  onPressed: () => load(next!),
                  child: const Text('Показать ещё'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
