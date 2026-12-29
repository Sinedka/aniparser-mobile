part of 'downloads_page.dart';

String _exportName(RecordData item) {
  String clean(Object? value, int limit) {
    final text = (value ?? '')
        .toString()
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Leave room for the episode number and extension on byte-limited volumes.
    var budget = limit * 2;
    return String.fromCharCodes(
      text.runes.takeWhile((rune) {
        budget -= utf8.encode(String.fromCharCode(rune)).length;
        return budget >= 0;
      }),
    ).trim();
  }

  final parts = [
    clean(titleOf(item), 52),
    'Серия ${clean(item['episode'], 12)}',
    clean(item['player'], 14),
    clean(item['dubber'], 24),
  ];
  return '${parts.where((s) => s.isNotEmpty).join(' - ')}.mp4';
}

Future<void> _exportVideos(BuildContext context, List<RecordData> items) async {
  if (items.isEmpty) return;
  final message = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ExportDialog(items),
  );
  if (context.mounted && message != null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog(this.items);
  final List<RecordData> items;
  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  static const channel = MethodChannel('aniparser/export');
  int index = 0, bytes = 0, total = 0;
  bool stopping = false;
  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      if (!mounted || call.method != 'progress') return;
      final values = (call.arguments as List).cast<int>();
      setState(() {
        index = values[0];
        bytes = values[1];
        total = values[2];
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) start();
    });
  }

  Future<void> start() async {
    String? message;
    try {
      final result = await channel.invokeMapMethod<String, dynamic>('export', [
        for (final item in widget.items)
          {'path': item['path'], 'name': _exportName(item)},
      ]);
      if (result != null) {
        final count = result['count'] as int;
        final status =
            result['error'] ??
            (result['cancelled'] == true
                ? 'Экспорт остановлен'
                : 'Экспорт завершён');
        message = '$status · Сохранено $count из ${widget.items.length}';
      }
    } on PlatformException catch (e) {
      message = e.message ?? 'Не удалось экспортировать видео';
    } on MissingPluginException {
      message = 'Экспорт доступен на Android';
    }
    if (mounted) Navigator.of(context).pop(message);
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[index];
    return PopScope(
      canPop: false,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Экспорт в файлы'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titleOf(item), maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Text(
              'Серия ${item['episode']} · ${index + 1} из ${widget.items.length}',
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: total == 0 ? null : (bytes / total).clamp(0, 1),
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 8),
            Text(
              total == 0
                  ? 'Подготовка…'
                  : '${fileSize(bytes)} из ${fileSize(total)}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: stopping
                ? null
                : () async {
                    setState(() => stopping = true);
                    try {
                      await channel.invokeMethod<void>('cancel');
                    } on PlatformException {
                      if (mounted) setState(() => stopping = false);
                    }
                  },
            child: Text(stopping ? 'Остановка…' : 'Остановить'),
          ),
        ],
      ),
    );
  }
}
