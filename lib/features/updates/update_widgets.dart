import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/adaptive_form_dialog.dart';
import 'app_updates.dart';

Future<void> showUpdateDetails(
  BuildContext context,
  AppUpdates updates,
  AvailableRelease release,
) => showDialog<void>(
  context: context,
  builder: (ctx) => AdaptiveFormDialog(
    title: 'Доступно обновление',
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${updates.currentVersion ?? 'Текущая версия'} → ${release.version}${release.beta ? ' Beta' : ''}',
          style: Theme.of(ctx).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Text(
          release.notes.isEmpty
              ? 'Подробности новой версии доступны на GitHub.'
              : release.notes,
        ),
        const SizedBox(height: 12),
        const Text('Вы сможете скачать APK со страницы официального релиза.'),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('Позже'),
      ),
      FilledButton(
        onPressed: () async {
          try {
            await updates.open(release);
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Не удалось открыть GitHub')),
              );
            }
          }
        },
        child: const Text('Скачать обновление'),
      ),
    ],
  ),
);

class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final updates = UpdateScope.of(context);
    final release = updates?.available;
    if (updates == null || release == null || !updates.showBanner) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.system_update_alt, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Доступна AniParser ${release.version}${release.beta ? ' Beta' : ''}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Скрыть это обновление',
                  onPressed: () => unawaited(updates.dismiss(release)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => showUpdateDetails(context, updates, release),
                child: const Text('Подробнее'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UpdateSettingsTile extends StatelessWidget {
  const UpdateSettingsTile({super.key});

  @override
  Widget build(BuildContext context) {
    final updates = UpdateScope.of(context);
    if (updates == null || !updates.enabled) return const SizedBox.shrink();
    final release = updates.available;
    final subtitle = switch ((updates.canCheck, updates.checking, release)) {
      (false, _, _) => 'Нет подключения',
      (_, true, _) => 'Проверяем…',
      (_, _, final AvailableRelease value) =>
        'Доступна версия ${value.version}${value.beta ? ' Beta' : ''}',
      _ when updates.failed => 'Не удалось проверить. Повторите позже.',
      _ when updates.checked => 'Установлена актуальная версия',
      _ => 'Проверить наличие новой версии',
    };
    return ListTile(
      leading: const Icon(Icons.system_update_alt),
      title: const Text('Обновления'),
      subtitle: Text(subtitle),
      trailing: updates.checking
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right),
      onTap: !updates.canCheck || updates.checking
          ? null
          : () async {
              await updates.check(force: true);
              if (!context.mounted) return;
              final current = updates.available;
              if (current != null) {
                await showUpdateDetails(context, updates, current);
              }
            },
    );
  }
}
