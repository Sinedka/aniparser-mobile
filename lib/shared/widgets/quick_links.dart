import 'package:material_ui/material_ui.dart';

import '../../app/offline_mode.dart';
import '../../features/downloads/download_queue.dart';

class DownloadShortcut extends StatelessWidget {
  const DownloadShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final active =
        DownloadScope.of(context)?.jobs.where((job) => job.active).length ?? 0;
    return IconButton(
      tooltip: 'Загрузки',
      onPressed: () => Navigator.pushNamed(context, '/downloads'),
      icon: Badge.count(
        count: active,
        isLabelVisible: active > 0,
        backgroundColor: Theme.of(context).colorScheme.primary,
        textColor: Theme.of(context).colorScheme.onPrimary,
        child: const Icon(Icons.download_outlined),
      ),
    );
  }
}

class QuickLinks extends StatelessWidget {
  const QuickLinks({super.key});
  @override
  Widget build(BuildContext context) {
    final downloads = DownloadScope.of(context);
    final files = downloads?.playable.length ?? 0;
    final active = downloads?.jobs.where((job) => job.active).length ?? 0;
    return Column(
      children: [
        if (OfflineScope.of(context) case final mode?)
          SwitchListTile(
            secondary: const Icon(Icons.cloud_off_rounded),
            title: const Text('Офлайн-режим'),
            subtitle: const Text('Только скачанные серии'),
            value: mode.manual,
            onChanged: (enabled) {
              if (Scaffold.maybeOf(context)?.isDrawerOpen == true)
                Navigator.of(context).pop();
              mode.setManual(enabled);
            },
          ),
        for (final (icon, title, subtitle, route) in [
          (
            Icons.download_outlined,
            'Загрузки',
            active > 0
                ? 'Активных заданий: $active · Файлов: $files'
                : 'На устройстве: $files',
            '/downloads',
          ),
          (
            Icons.calendar_month_outlined,
            'Расписание',
            'Выход новых серий',
            '/schedule',
          ),
          (
            Icons.settings_outlined,
            'Настройки',
            'Плеер и информация о приложении',
            '/settings',
          ),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final nav = Navigator.of(context);
              if (Scaffold.maybeOf(context)?.isDrawerOpen == true) nav.pop();
              nav.pushNamed(route);
            },
          ),
      ],
    );
  }
}
