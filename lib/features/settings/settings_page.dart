import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/page_header.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Настройки'),
    body: ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.play_circle_outline),
          title: const Text('Настройки плеера'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pushNamed(context, '/settings/player'),
        ),
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: const Text('Журналы'),
          subtitle: const Text('Приложение, ядро и сетевые запросы'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pushNamed(context, '/settings/logs'),
        ),
        const ListTile(
          title: Text('О приложении'),
          subtitle: Text('AniParser Mobile'),
        ),
      ],
    ),
  );
}
