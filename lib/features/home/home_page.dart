import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../lists/lists_page.dart';
import '../../shared/widgets/quick_links.dart';
import '../account/notifications_page.dart';
import '../updates/update_widgets.dart';
import 'poster_shelf.dart';

class HomePage extends StatelessWidget {
  const HomePage(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: const PageStorageKey('home'),
    slivers: [
      SliverAppBar(
        title: const Text(
          'AniParser',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [NotificationBell(core), const DownloadShortcut()],
        primary: false,
        forceMaterialTransparency: true,
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        sliver: SliverList.list(
          children: [
            const UpdateBanner(),
            PosterShelf(
              'Продолжить просмотр',
              '/library?tab=history',
              core,
              history: true,
            ),
            PosterShelf('Онгоинги', '/schedule', core),
            ListsPage(core, shelf: true),
          ],
        ),
      ),
    ],
  );
}
