import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../diagnostics/journal.dart';
import '../features/account/account_page.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/search/search_page.dart';
import '../shared/widgets/quick_links.dart';
import '../shared/widgets/effects.dart';
import 'theme.dart';

class AppShell extends StatefulWidget {
  const AppShell(
    this.core, {
    super.key,
    this.initialTab = 0,
    this.sessionRevision = 0,
    this.invite,
    this.collection = 'history',
    this.initialSearchFilters = const {},
  });
  final CoreCall core;
  final int initialTab;
  final int sessionRevision;
  final String? invite;
  final String collection;
  final RecordData initialSearchFilters;
  @override
  State<AppShell> createState() => _ShellState();
}

class _ShellState extends State<AppShell> {
  late int tab = widget.initialTab;
  int direction = 1;
  int profileGeneration = 0;
  final visited = <int>{};
  final tabHistory = <int>[];

  void selectTab(int destination) {
    if (tab == destination) return;
    FocusManager.instance.primaryFocus?.unfocus();
    appJournal.add(
      'Раздел · ${const ['Главная', 'Поиск', 'Моё', 'Аккаунт'][destination]}',
    );
    setState(() {
      tabHistory.remove(destination);
      tabHistory.add(tab);
      direction = destination.compareTo(tab);
      tab = destination;
    });
  }

  @override
  Widget build(BuildContext context) {
    visited.add(tab);
    final revision = (profileGeneration, widget.sessionRevision);
    final pages = [
      KeyedSubtree(
        key: ValueKey("home$revision"),
        child: HomePage(widget.core),
      ),
      SearchPage(widget.core, initialFilters: widget.initialSearchFilters),
      KeyedSubtree(
        key: ValueKey("library$revision"),
        child: LibraryPage(widget.core, widget.collection),
      ),
      AccountPage(
        widget.core,
        key: ValueKey(widget.sessionRevision),
        active: tab == 3,
        invite: widget.invite,
        onProfile: () => setState(() => profileGeneration++),
      ),
    ];
    return PopScope(
      canPop: tabHistory.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tabHistory.isNotEmpty)
          setState(() {
            direction = tabHistory.last.compareTo(tab);
            tab = tabHistory.removeLast();
          });
      },
      child: Scaffold(
        extendBody: true,
        drawer: Drawer(
          backgroundColor: Colors.transparent,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: FrostedPanel(
            radius: const BorderRadius.horizontal(right: Radius.circular(16)),
            child: SafeArea(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 24, 16, 16),
                    child: Text(
                      'AniParser',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const Divider(height: 1),
                  const QuickLinks(),
                ],
              ),
            ),
          ),
        ),
        body: AmbientSurface(
          alignment: Alignment(-.88 + tab * .58, -.94),
          child: SafeArea(
            bottom: false,
            child: Entrance(
              revision: tab,
              offset: Offset(22.0 * direction, 0),
              child: IndexedStack(
                index: tab,
                children: [
                  for (int i = 0; i < pages.length; i++)
                    TickerMode(
                      enabled: i == tab,
                      child: visited.contains(i) ? pages[i] : const SizedBox(),
                    ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: FrostedPanel(
          radius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: NavigationBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 280),
            selectedIndex: tab,
            onDestinationSelected: selectTab,
            indicatorColor: green.withValues(alpha: .20),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Главная',
              ),
              NavigationDestination(icon: Icon(Icons.search), label: 'Поиск'),
              NavigationDestination(
                icon: Icon(Icons.bookmarks_outlined),
                selectedIcon: Icon(Icons.bookmarks_rounded),
                label: 'Моё',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Аккаунт',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
