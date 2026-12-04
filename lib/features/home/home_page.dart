import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'poster_shelf.dart';

class HomePage extends StatelessWidget {
  const HomePage(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: const PageStorageKey('home'),
    slivers: [
      const SliverAppBar(
        title: Text('AniParser'),
        primary: false,
        forceMaterialTransparency: true,
      ),
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverList.list(
          children: [
            PosterShelf(
              'Продолжить просмотр',
              '/library?tab=history',
              core,
              history: true,
            ),
            PosterShelf('Онгоинги', '/schedule', core),
          ],
        ),
      ),
    ],
  );
}
