import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../diagnostics/journal.dart';
import '../features/account/account_page.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/search/search_page.dart';
import 'theme.dart';

class AppShell extends StatefulWidget {
  const AppShell(
    this.core, {
    super.key,
    this.initialTab = 0,
    this.collection = 'history',
    this.initialSearchFilters = const {},
  });
  final CoreCall core;
  final int initialTab;
  final String collection;
  final RecordData initialSearchFilters;
  @override
  State<AppShell> createState() => _ShellState();
}

class _ShellState extends State<AppShell> {
  late int tab = widget.initialTab;
  final visited = <int>{};
  final tabHistory = <int>[];

  void selectTab(int destination) {
    if (tab == destination) return;
    appJournal.add(
      'Раздел · ${const ['Главная', 'Поиск', 'Моё', 'Аккаунт'][destination]}',
    );
    setState(() {
      tabHistory.remove(destination);
      tabHistory.add(tab);
      tab = destination;
    });
  }

  @override
  Widget build(BuildContext context) {
    visited.add(tab);
    final pages = [
      HomePage(widget.core),
      SearchPage(widget.core, initialFilters: widget.initialSearchFilters),
      LibraryPage(widget.core, widget.collection),
      const AccountPage(),
    ];
    return PopScope(
      canPop: tabHistory.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tabHistory.isNotEmpty)
          setState(() => tab = tabHistory.removeLast());
      },
      child: Scaffold(
        drawer: Drawer(
          child: SafeArea(
            child: ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Настройки'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/settings');
              },
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: tab,
            children: [
              for (int i = 0; i < pages.length; i++)
                visited.contains(i) ? pages[i] : const SizedBox(),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: selectTab,
          indicatorColor: green.withValues(alpha: .20),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Главная',
            ),
            NavigationDestination(icon: Icon(Icons.search), label: 'Поиск'),
            NavigationDestination(
              icon: Icon(Icons.bookmarks_outlined),
              label: 'Моё',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Аккаунт',
            ),
          ],
        ),
      ),
    );
  }
}
