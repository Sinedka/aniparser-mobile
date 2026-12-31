import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/page_header.dart';
import '../account/person_page.dart';
import '../account/presence.dart';
import '../library/collections.dart';

const _audiences = {'all': 'Все', 'friends': 'Друзья', 'none': 'Никто'};

class PrivacyPage extends StatefulWidget {
  const PrivacyPage(this.core, {super.key});
  final CoreCall core;
  @override
  State<PrivacyPage> createState() => _PrivacyState();
}

class _PrivacyState extends State<PrivacyPage> {
  RecordData? values;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([String? key, String? value]) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await widget.core('friends', {
        'action': key == null ? 'privacy' : 'set_privacy',
        if (key != null) ...{'section': key, 'visibility': value},
      });
      values = data['privacy'] as RecordData;
      if (mounted && key == 'activity') Presence.of(context)?.changed();
    } catch (_) {
      error = key == null
          ? 'Не удалось загрузить настройки.'
          : 'Не удалось сохранить изменение. Обновите настройки.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose(String key, String label) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (final entry in _audiences.entries)
                ListTile(
                  leading: Icon(switch (entry.key) {
                    'all' => Icons.public,
                    'friends' => Icons.people_outline,
                    _ => Icons.lock_outline,
                  }),
                  title: Text(entry.value),
                  trailing: values![key] == entry.key
                      ? Icon(
                          Icons.check,
                          color: Theme.of(ctx).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.pop(ctx, entry.key),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && selected != null && selected != values![key])
      await load(key, selected);
  }

  Widget tile(String key, String label, IconData icon) => ListTile(
    leading: Icon(icon),
    title: Text(label),
    subtitle: Text(_audiences[values![key]] ?? 'Друзья'),
    trailing: const Icon(Icons.expand_more),
    onTap: busy ? null : () => choose(key, label),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Приватность'),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!),
            TextButton(
              onPressed: busy ? null : load,
              child: const Text('Обновить'),
            ),
          ],
          if (values != null) ...[
            Text(
              'Кто видит мою активность',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: tile(
                'activity',
                'Статус и текущее аниме',
                Icons.play_circle_outline,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Кто видит мои списки',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (final entry in profileSections.entries)
                    tile(entry.key, groups[entry.key]!, entry.value),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '«Все» — любой пользователь AniParser, вошедший в аккаунт. Закрытые списки и количество аниме в них видны только вам.',
            ),
          ],
        ],
      ),
    ),
  );
}
