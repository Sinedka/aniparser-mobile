import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'poster_shelf.dart';

class HomePage extends StatelessWidget {
  const HomePage(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('home'),
    padding: const EdgeInsets.all(16),
    children: [
      PosterShelf(
        'Продолжить просмотр',
        '/library?tab=history',
        core,
        history: true,
      ),
      PosterShelf('Онгоинги', '/schedule', core),
    ],
  );
}
