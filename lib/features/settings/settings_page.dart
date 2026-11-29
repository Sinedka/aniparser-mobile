import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/page_header.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    appBar: PageHeader('Настройки'),
    body: ListTile(
      title: Text('О приложении'),
      subtitle: Text('AniParser Mobile'),
    ),
  );
}
