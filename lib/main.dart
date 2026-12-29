import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/failure_message.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
