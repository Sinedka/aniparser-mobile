import 'package:material_ui/material_ui.dart';

class QueryView extends StatefulWidget {
  const QueryView(this.load, this.render, {super.key, required this.loading});
  final Widget loading;
  final Future<dynamic> Function() load;
  final Widget Function(dynamic) render;
  @override
  State<QueryView> createState() => _QueryState();
}

class _QueryState extends State<QueryView> {
  late Future<dynamic> result = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: result,
    builder: (_, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return Semantics(
          label: 'Загрузка',
          excludeSemantics: true,
          child: widget.loading,
        );
      if (snapshot.hasError)
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ошибка загрузки\n${snapshot.error}',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              TextButton(
                onPressed: () => setState(() => result = widget.load()),
                child: const Text('Повторить'),
              ),
            ],
          ),
        );
      return widget.render(snapshot.data);
    },
  );
}
