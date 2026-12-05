import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'diagnostics/journal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final reportFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    appJournal.add(
      'Flutter · ${details.exception.runtimeType}',
      level: LogLevel.error,
    );
    reportFlutterError?.call(details);
  };
  final dispatcher = PlatformDispatcher.instance;
  final reportUnhandledError = dispatcher.onError;
  dispatcher.onError = (error, stack) {
    appJournal.add(
      'Необработанная ошибка · ${error.runtimeType}',
      level: LogLevel.error,
    );
    return reportUnhandledError?.call(error, stack) ?? false;
  };
  AppLifecycleListener(
    onStateChange: (state) =>
        appJournal.add('Состояние приложения · ${state.name}'),
  );
  appJournal.add('Запуск приложения');
  runApp(const AniParser());
}
