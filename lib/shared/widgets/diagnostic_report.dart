import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

export 'package:aniparser_core/diagnostic_report.dart';

Future<void> copyReport(BuildContext context, String report) async {
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: report));
    message = 'Отчёт скопирован';
  } catch (_) {
    message = 'Нет доступа к буферу обмена';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
