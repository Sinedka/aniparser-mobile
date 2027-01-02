import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/page_header.dart';
import '../downloads/download_queue.dart';
import '../updates/update_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final version = DownloadScope.of(context)?.appVersion;
    return Scaffold(
      appBar: const PageHeader('Настройки'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('Аккаунт'),
                    subtitle: const Text(
                      'Профиль, почта, приватность и устройства',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        Navigator.pushNamed(context, '/settings/account'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.play_circle_outline),
                    title: const Text('Настройки плеера'),
                    subtitle: const Text('Скорость, перемотка и автопереход'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        Navigator.pushNamed(context, '/settings/player'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: const Text('Загрузки'),
                    subtitle: const Text('Очередь и память устройства'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushNamed(context, '/downloads'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.article_outlined),
                    title: const Text('Журналы'),
                    subtitle: const Text('Приложение, ядро и сетевые запросы'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushNamed(context, '/settings/logs'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const UpdateSettingsTile(),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('О приложении'),
              subtitle: Text(
                [
                  'AniParser Mobile',
                  if (version?.isNotEmpty == true) version!,
                ].join(' · '),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
