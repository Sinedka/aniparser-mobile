import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/diagnostics/journal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Settings journals display, filter, copy and clear separate sources',
    (tester) async {
      const coreChannel = MethodChannel('aniparser/ipc');
      final messenger = tester.binding.defaultBinaryMessenger;
      var native = '1000\tinfo\tIPC готов\n2000\twarning\tHTTP 503 · 247 мс';
      String? copied;
      messenger.setMockMethodCallHandler(coreChannel, (call) async {
        if (call.method == 'clearCoreLogs') native = '';
        return native;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });
      addTearDown(() {
        appJournal.clear();
        messenger.setMockMethodCallHandler(coreChannel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(AniParser(core: (_, _) async => []));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Журналы'));
      await tester.pumpAndSettle();
      appJournal.add('Состояние приложения · resumed');
      await tester.pumpAndSettle();
      expect(find.text('Состояние приложения · resumed'), findsOneWidget);

      await tester.tap(find.text('Ядро'));
      await tester.pumpAndSettle();
      expect(find.text('HTTP 503 · 247 мс'), findsOneWidget);
      expect(find.text('Состояние приложения · resumed'), findsNothing);

      await tester.tap(find.byTooltip('Только предупреждения и ошибки'));
      await tester.pumpAndSettle();
      expect(find.text('IPC готов'), findsNothing);
      expect(find.text('HTTP 503 · 247 мс'), findsOneWidget);

      await tester.tap(find.byTooltip('Копировать записи'));
      await tester.pumpAndSettle();
      expect(copied, contains('[warning] HTTP 503 · 247 мс'));
      expect(copied, isNot(contains('IPC готов')));

      await tester.tap(find.byTooltip('Очистить журнал'));
      await tester.pumpAndSettle();
      expect(native, isEmpty);
      expect(find.text('HTTP 503 · 247 мс'), findsNothing);

      await tester.tap(find.text('Приложение'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Все записи'));
      await tester.pumpAndSettle();
      expect(find.text('Состояние приложения · resumed'), findsOneWidget);
      await tester.tap(find.byTooltip('Очистить журнал'));
      await tester.pumpAndSettle();
      expect(find.text('Пока нет записей'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
