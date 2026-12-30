import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/failure_message.dart';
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
  final appMessages = GlobalKey<ScaffoldMessengerState>();
  if (kReleaseMode) {
    // Preserve Flutter's developer diagnostics in debug and profile builds.
    ErrorWidget.builder = (_) => const _UnavailableView();
    PlatformDispatcher.instance.onError = (error, stack) {
      // Keep framework diagnostics and the original stack for uncaught failures.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      final messenger = appMessages.currentState;
      if (messenger == null || !messenger.mounted) return false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!messenger.mounted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                failureMessage(
                  error,
                  'Не удалось выполнить действие. Повторите попытку.',
                ),
              ),
            ),
          );
      });
      WidgetsBinding.instance.scheduleFrame();
      return true;
    };
  }
  if (!kReleaseMode) {
    final dispatcher = PlatformDispatcher.instance;
    final reportUnhandledError = dispatcher.onError;
    dispatcher.onError = (error, stack) {
      appJournal.add(
        'Необработанная ошибка · ${error.runtimeType}',
        level: LogLevel.error,
      );
      return reportUnhandledError?.call(error, stack) ?? false;
    };
  }
  AppLifecycleListener(
    onStateChange: (state) =>
        appJournal.add('Состояние приложения · ${state.name}'),
  );
  appJournal.add('Запуск приложения');
  runApp(AniParser(messengerKey: appMessages));
}

class _UnavailableView extends StatelessWidget {
  const _UnavailableView();

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.maybeOf(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xff101010),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Не удалось показать данные.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white),
                ),
                if (navigator != null)
                  TextButton(
                    onPressed: () =>
                        navigator.pushNamedAndRemoveUntil('/', (_) => false),
                    child: const Text('На главную'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
