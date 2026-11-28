import 'package:material_ui/material_ui.dart';

import 'core.dart';
import 'catalog.dart';

void main() => runApp(const AniParser());

const green = Color(0xff1ed760);
const background = Color(0xff0b0b0b);
const panel = Color(0xff111111);

class AniParser extends StatelessWidget {
  const AniParser({super.key, this.core = callCore});
  final CoreCall core;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AniParser',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: green,
        secondary: green,
        surface: panel,
        onSurface: Color(0xfff5f5f5),
      ),
      cardColor: const Color(0xff141414),
      appBarTheme: const AppBarTheme(backgroundColor: panel, centerTitle: true),
    ),
    onGenerateRoute: (settings) {
      final uri = Uri.parse(settings.name ?? '/');
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          if (uri.path == '/schedule') return Schedule(core);
          if (uri.path == '/settings')
            return const Scaffold(
              appBar: PageHeader('Настройки'),
              body: ListTile(
                title: Text('О приложении'),
                subtitle: Text('AniParser Mobile'),
              ),
            );
          if (uri.pathSegments.firstOrNull == 'anime') {
            final id = int.tryParse(uri.pathSegments.last);
            if (id != null) return Details(core, id);
          }
          return Shell(
            core,
            initialTab:
                const {'/search': 1, '/library': 2, '/account': 3}[uri.path] ??
                0,
            collection: uri.queryParameters['tab'] ?? 'history',
          );
        },
      );
    },
  );
}

class PageHeader extends StatelessWidget implements PreferredSizeWidget {
  const PageHeader(this.title, {super.key});
  final String title;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) => AppBar(title: Text(title));
}

class Shell extends StatefulWidget {
  const Shell(
    this.core, {
    super.key,
    this.initialTab = 0,
    this.collection = 'history',
  });
  final CoreCall core;
  final int initialTab;
  final String collection;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int tab = widget.initialTab;
  final visited = <int>{};
  final tabHistory = <int>[];

  void selectTab(int destination) {
    if (tab == destination) return;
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
      Home(widget.core),
      Search(widget.core),
      LibraryPage(widget.core, widget.collection),
      const Center(child: Chip(label: Text('В процессе'))),
    ];
    return PopScope(
      canPop: tabHistory.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tabHistory.isNotEmpty)
          setState(() => tab = tabHistory.removeLast());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('AniParser')),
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
        body: IndexedStack(
          index: tab,
          children: [
            for (int i = 0; i < pages.length; i++)
              visited.contains(i) ? pages[i] : const SizedBox(),
          ],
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
