import 'dart:convert';
import 'dart:math';

import '../../shared/widgets/adaptive_form_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import 'list_api.dart';

class ListEditor extends StatefulWidget {
  const ListEditor(this.core, {super.key, this.data, this.add});
  final CoreCall core;
  final RecordData? data, add;
  @override
  State<ListEditor> createState() => _EditorState();
}

class _EditorState extends State<ListEditor> {
  late final RecordData old = widget.data?['list'] ?? <String, dynamic>{};
  late final title = TextEditingController(text: old['title']);
  late final description = TextEditingController(text: old['description']);
  late String kind = old['kind'] ?? 'top', audience = old['audience'] ?? 'none';
  final items = <RecordData>[];
  bool busy = false;
  String? _pendingDraft, _operation;

  String _operationFor(RecordData draft) {
    final encoded = jsonEncode(draft);
    if (_pendingDraft != encoded) {
      final random = Random.secure();
      _operation = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _pendingDraft = encoded;
    }
    return _operation!;
  }

  @override
  void initState() {
    super.initState();
    for (final it in rows(widget.data?['items'] ?? [])) {
      items.add({...it});
    }
    if (widget.add case final anime?) items.add(anime);
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  void notify(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  Future<void> save() async {
    if (title.text.trim().isEmpty) return notify('Введите название');
    if (items.isEmpty && audience != 'none')
      return notify('Добавьте аниме перед публикацией');
    setState(() => busy = true);
    try {
      final draft = <String, dynamic>{
        'kind': kind,
        'title': title.text.trim(),
        'description': description.text.trim(),
        'audience': audience,
        'items': items,
      };
      final data = await listCall(widget.core, 'save', {
        ...draft,
        if (widget.data == null)
          'operation_id': _operationFor(draft)
        else ...{
          'list_id': old['list_id'],
          'revision': old['revision'],
        },
      });
      listRevision.value++;
      if (mounted) Navigator.pop(context, data);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        notify(listError(e));
      }
    }
  }

  Future<void> note(int i) async {
    var text = items[i]['note'] as String? ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AdaptiveFormDialog(
        title: 'Описание в подборке',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(items[i]['title'] as String),
            const SizedBox(height: 12),
            LabeledFormField(
              label: 'Описание в списке',
              help: 'Оставьте поле пустым, чтобы показать описание аниме из каталога.',
              child: TextFormField(
                initialValue: text,
                autofocus: true,
                minLines: 2,
                maxLines: 5,
                maxLength: 500,
                onChanged: (v) => text = v,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, text.trim()),
            child: const Text('Готово'),
          ),
        ],
      ),
    );
    if (mounted && result != null) setState(() => items[i]['note'] = result);
  }

  Future<void> add() async {
    final anime = await showListPage<RecordData>(
      context,
      _Picker(widget.core, items.map((e) => e['anime_id']).toSet()),
    );
    if (mounted && anime != null) setState(() => items.add(anime));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.data == null ? 'Новая подборка' : 'Редактирование'),
      actions: [
        IconButton(
          tooltip: 'Сохранить',
          onPressed: busy ? null : save,
          icon: const Icon(Icons.check),
        ),
      ],
    ),
    body: SafeArea(
      child: AbsorbPointer(
        absorbing: busy,
        child: ReorderableListView.builder(
          padding: const EdgeInsets.all(16),
          buildDefaultDragHandles: false,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (busy) const LinearProgressIndicator(),
              if (widget.data == null)
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'top', label: Text('Топ')),
                    ButtonSegment(value: 'list', label: Text('Список')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (v) => setState(() => kind = v.first),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              TextField(
                controller: description,
                maxLength: 1000,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Описание'),
              ),
              LabeledFormField(
                label: 'Кто может смотреть',
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: audience,
                  items: [
                    for (final e in audiences.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => audience = v!),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: items.length >= 100 ? null : add,
                icon: const Icon(Icons.add),
                label: Text('Добавить аниме · ${items.length}/100'),
              ),
              if (items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    kind == 'top'
                        ? 'Перетащите за ☰, чтобы изменить место. Нажмите на аниме, чтобы добавить описание.'
                        : 'Нажмите на аниме, чтобы добавить описание.',
                  ),
                ),
            ],
          ),
          itemCount: items.length,
          onReorderItem: (from, to) =>
              setState(() => items.insert(to, items.removeAt(from))),
          itemBuilder: (_, i) => Card(
            key: ValueKey(items[i]['anime_id']),
            child: ListTile(
              contentPadding: const EdgeInsets.only(left: 12),
              leading: kind == 'top'
                  ? ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.drag_handle),
                            Text(' ${i + 1}'),
                          ],
                        ),
                      ),
                    )
                  : null,
              title: Text(items[i]['title']),
              subtitle: Text(
                (items[i]['note'] ?? '') == ''
                    ? 'Добавить описание'
                    : items[i]['note'],
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => note(i),
              trailing: IconButton(
                tooltip: 'Убрать из списка',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => items.removeAt(i)),
              ),
            ),
          ),
          footer: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: FilledButton(
              onPressed: busy ? null : save,
              child: const Text('Сохранить'),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Picker extends StatefulWidget {
  const _Picker(this.core, this.selected);
  final CoreCall core;
  final Set<dynamic> selected;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  List<RecordData> results = [];
  String? message;
  bool loading = false;
  int generation = 0;
  Future<void> search(String query) async {
    final id = ++generation;
    if (query.trim().isEmpty) {
      setState(() {
        loading = false;
        results = [];
        message = 'Введите название';
      });
      return;
    }
    setState(() {
      loading = true;
      message = null;
      results = [];
    });
    try {
      final data = rows(
        await widget.core('search', {'query': query.trim(), 'offset': 0}),
      );
      if (!mounted || generation != id) return;
      results = data.map(card).toList();
      if (results.isEmpty) message = 'Ничего не найдено';
    } catch (_) {
      if (mounted && generation == id)
        message = 'Поиск недоступен. Повторите попытку.';
    } finally {
      if (mounted && generation == id) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Добавить аниме')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: search,
              decoration: const InputDecoration(
                labelText: 'Название аниме',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (message != null) Text(message!),
          Expanded(
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (_, i) {
                final anime = results[i], id = anime['anime_id'];
                final added = widget.selected.contains(id);
                return ListTile(
                  title: Text(titleOf(anime)),
                  subtitle: anime['year'] == null
                      ? null
                      : Text('${anime["year"]}'),
                  trailing: Icon(added ? Icons.check : Icons.add),
                  enabled: !added,
                  onTap: () => Navigator.pop(context, <String, dynamic>{
                    'anime_id': id,
                    'title': titleOf(anime),
                    'note': '',
                  }),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
