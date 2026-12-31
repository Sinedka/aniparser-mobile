import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../library/collections.dart';

const _ipc = MethodChannel('aniparser/ipc');

Future<List<RecordData>> episodeAlerts() async {
  try {
    final values = await _ipc.invokeListMethod<String>('episodeAlerts');
    return [
      for (final value in values ?? <String>[]) jsonDecode(value) as RecordData,
    ]..sort((a, b) => ((b['time'] ?? 0) as int).compareTo(a['time'] ?? 0));
  } on MissingPluginException {
    return [];
  }
}

class EpisodeAlertButton extends StatefulWidget {
  const EpisodeAlertButton({
    super.key,
    required this.id,
    required this.title,
    required this.sources,
  });
  final int id;
  final String title;
  final List<RecordData> sources;

  @override
  State<EpisodeAlertButton> createState() => _EpisodeAlertButtonState();
}

class _EpisodeAlertButtonState extends State<EpisodeAlertButton> {
  RecordData? rule;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    libraryRevision.addListener(load);
    load();
  }

  @override
  void dispose() {
    libraryRevision.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    List<RecordData> items;
    try {
      items = await episodeAlerts();
    } on PlatformException {
      if (mounted) setState(() => busy = false);
      return;
    }
    if (mounted)
      setState(() {
        rule = items.where((r) => r['id'] == widget.id).firstOrNull;
        busy = false;
      });
  }

  Future<void> edit() async {
    final choices = <String, Set<String>>{};
    for (final source in widget.sources) {
      choices[source['name']] = {
        for (final d in rows(source['dubbers'])) d['name'] as String,
      };
    }
    final old = rule;
    String? player = old?['player'];
    String? dub = old?['dub'];
    // Keep an existing subscription editable while its source is unavailable.
    if (player != null && dub != null)
      choices.putIfAbsent(player, () => {}).add(dub);
    var mode = old == null
        ? 0
        : player == null
        ? 1
        : 2;
    player ??= choices.keys.firstOrNull;
    dub ??= choices[player]?.firstOrNull;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Уведомления об аниме',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                RadioGroup<int>(
                  groupValue: mode,
                  onChanged: (v) => update(() => mode = v!),
                  child: Column(
                    children: [
                      const RadioListTile<int>(
                        contentPadding: EdgeInsets.zero,
                        value: 0,
                        title: Text('Не уведомлять'),
                      ),
                      const RadioListTile<int>(
                        contentPadding: EdgeInsets.zero,
                        value: 1,
                        title: Text('Новая серия'),
                        subtitle: Text('Как только появится в любой озвучке'),
                      ),
                      RadioListTile<int>(
                        contentPadding: EdgeInsets.zero,
                        value: 2,
                        enabled: choices.isNotEmpty,
                        title: const Text('В выбранной озвучке'),
                        subtitle: choices.isEmpty
                            ? const Text('Плееры пока недоступны')
                            : null,
                      ),
                    ],
                  ),
                ),
                if (mode == 2) ...[
                  const SizedBox(height: 8),
                  selector(
                    'Плеер',
                    choices.keys,
                    player!,
                    (v) => update(() {
                      player = v;
                      if (!choices[v]!.contains(dub)) dub = choices[v]!.first;
                    }),
                  ),
                  const SizedBox(height: 12),
                  selector(
                    'Озвучка',
                    choices[player]!,
                    dub!,
                    (v) => update(() => dub = v),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Сохранить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    if (mode == 0 && old == null) return;
    if (mode != 2) {
      player = null;
      dub = null;
    }
    if (mode != 0 &&
        old != null &&
        old['player'] == player &&
        old['dub'] == dub)
      return;
    final data = {
      'id': widget.id,
      'title': widget.title,
      'enabled': mode != 0,
      if (mode == 2) ...{'player': player, 'dub': dub},
    };
    setState(() => busy = true);
    try {
      final allowed = await _ipc.invokeMethod<bool>(
        'saveEpisodeAlert',
        jsonEncode(data),
      );
      if (!mounted) return;
      setState(() => rule = mode == 0 ? null : data);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            allowed == false
                ? 'Разрешите уведомления в Android'
                : mode == 0
                ? 'Уведомления отключены'
                : 'Вы получите уведомление о новой серии',
          ),
          action: allowed == false
              ? SnackBarAction(
                  label: 'Настройки',
                  onPressed: () =>
                      _ipc.invokeMethod<void>('episodeAlertSettings'),
                )
              : null,
        ),
      );
    } on PlatformException {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить уведомления')),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget selector(
    String label,
    Iterable<String> values,
    String value,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final v in values)
        DropdownMenuItem(
          value: v,
          child: Text(v, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) {
      if (v != null) change(v);
    },
  );

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: 'Уведомления об аниме',
    isSelected: rule != null,
    icon: const Icon(Icons.notifications_none_rounded),
    selectedIcon: Icon(
      Icons.notifications_active_rounded,
      color: Theme.of(context).colorScheme.primary,
    ),
    onPressed: busy ? null : edit,
  );
}
