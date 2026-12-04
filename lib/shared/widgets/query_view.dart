import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';

class QueryView extends StatefulWidget {
  const QueryView(
    this.load,
    this.render, {
    super.key,
    required this.loading,
    this.revision = 0,
  });

  final Widget loading;
  final Future<dynamic> Function(CachedResult) load;
  final Widget Function(dynamic) render;
  final int revision;

  @override
  State<QueryView> createState() => _QueryState();
}

class _QueryState extends State<QueryView> {
  dynamic data;
  bool hasData = false;
  Object? error;
  int request = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(QueryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) load();
  }

  Future<void> load() async {
    final current = ++request;
    error = null;
    void show(dynamic result) {
      if (!mounted || current != request) return;
      setState(() {
        data = result;
        hasData = true;
      });
    }

    try {
      show(await widget.load(show));
    } catch (failure) {
      if (mounted && current == request) setState(() => error = failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (hasData) return widget.render(data);
    if (error == null) {
      return Semantics(
        label: 'Загрузка',
        excludeSemantics: true,
        child: widget.loading,
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Ошибка загрузки\n$error',
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          TextButton(
            onPressed: () => setState(() {
              load();
            }),
            child: const Text('Повторить'),
          ),
        ],
      ),
    );
  }
}
