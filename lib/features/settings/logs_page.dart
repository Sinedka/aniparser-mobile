import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../diagnostics/journal.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage>
    with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('aniparser/ipc');
  late final _tabs = TabController(length: 2, vsync: this);
  late final Timer _poll;
  var _coreEntries = <LogEntry>[];
  String? _coreStatus;
  int _selectedTab = 0;
  bool _busy = false;
  bool _loadedCore = false;
  bool _onlyProblems = false;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_tabChanged);
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_tabs.index == 1) unawaited(_readCore());
    });
  }

  void _tabChanged() {
    if (_tabs.index == _selectedTab) return;
    setState(() => _selectedTab = _tabs.index);
    if (_selectedTab == 1) unawaited(_readCore());
  }

  Future<void> _readCore({bool clear = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _channel
          .invokeMethod<String>(clear ? 'clearCoreLogs' : 'coreLogs')
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() {
        _coreStatus = result == null ? 'Сервис ядра недоступен' : null;
        if (result != null) {
          _coreEntries = result
              .split('\n')
              .reversed
              .map(LogEntry.fromNative)
              .whereType<LogEntry>()
              .toList();
        }
      });
    } on MissingPluginException {
      if (mounted) {
        setState(
          () => _coreStatus = 'Журнал встроенного ядра доступен на Android',
        );
      }
    } on Exception {
      if (mounted) {
        setState(() => _coreStatus = 'Не удалось получить журнал ядра');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _loadedCore = true;
        });
      }
    }
  }

  Future<void> _copy(List<LogEntry> entries) async {
    await Clipboard.setData(
      ClipboardData(text: entries.reversed.map((e) => e.exportLine).join('\n')),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Записи скопированы')));
  }

  @override
  void dispose() {
    _poll.cancel();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appJournal,
    builder: (context, _) {
      final appSnapshot = appJournal.entries;
      final appEntries = _visible(appSnapshot);
      final coreEntries = _visible(_coreEntries);
      final coreTab = _tabs.index == 1;
      final entries = coreTab ? coreEntries : appEntries;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Журналы'),
          actions: [
            IconButton(
              tooltip: _onlyProblems
                  ? 'Все записи'
                  : 'Только предупреждения и ошибки',
              isSelected: _onlyProblems,
              icon: const Icon(Icons.filter_list),
              onPressed: () => setState(() => _onlyProblems = !_onlyProblems),
            ),
            IconButton(
              tooltip: 'Копировать записи',
              icon: const Icon(Icons.copy_outlined),
              onPressed: entries.isEmpty ? null : () => _copy(entries),
            ),
            IconButton(
              tooltip: 'Очистить журнал',
              icon: const Icon(Icons.delete_outline),
              onPressed:
                  (coreTab
                      ? _coreEntries.isEmpty || _busy
                      : appSnapshot.isEmpty)
                  ? null
                  : coreTab
                  ? () => _readCore(clear: true)
                  : appJournal.clear,
            ),
          ],
          bottom: TabBar(
            controller: _tabs,
            tabs: const [
              Tab(text: 'Приложение'),
              Tab(text: 'Ядро'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            controller: _tabs,
            children: [
              _logList(appEntries, const PageStorageKey('app-logs')),
              Column(
                children: [
                  if (_coreStatus case final status?)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(status, textAlign: TextAlign.center),
                    ),
                  Expanded(
                    child: !_loadedCore && _busy
                        ? const Center(child: CircularProgressIndicator())
                        : _logList(
                            coreEntries,
                            const PageStorageKey('core-logs'),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  List<LogEntry> _visible(List<LogEntry> entries) => _onlyProblems
      ? entries.where((entry) => entry.level != LogLevel.info).toList()
      : entries;

  Widget _logList(List<LogEntry> entries, Key key) {
    if (entries.isEmpty) {
      return Center(
        child: Text(
          _onlyProblems ? 'Нет предупреждений и ошибок' : 'Пока нет записей',
        ),
      );
    }
    return ListView.separated(
      key: key,
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final (icon, label) = switch (entry.level) {
          LogLevel.info => (Icons.info_outline, 'Информация'),
          LogLevel.warning => (Icons.warning_amber_outlined, 'Предупреждение'),
          LogLevel.error => (Icons.error_outline, 'Ошибка'),
        };
        return ListTile(
          dense: true,
          leading: Tooltip(message: label, child: Icon(icon, size: 20)),
          title: Text(entry.message),
          subtitle: Text(entry.clock),
        );
      },
    );
  }
}
