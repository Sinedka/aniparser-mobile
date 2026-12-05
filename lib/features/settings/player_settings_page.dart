import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/page_header.dart';
import '../player/player_preferences.dart';
import '../player/video_buffer_setting.dart';

class PlayerSettingsPage extends StatefulWidget {
  const PlayerSettingsPage(this.core, {super.key});

  final CoreCall core;

  @override
  State<PlayerSettingsPage> createState() => _PlayerSettingsPageState();
}

class _PlayerSettingsPageState extends State<PlayerSettingsPage> {
  PlayerPreferences? preferences;
  int? bufferDraft;
  bool savingPreferences = false, savingBuffer = false;

  @override
  void initState() {
    super.initState();
    unawaited(loadPreferences());
  }

  Future<void> loadPreferences() async {
    var saved = const PlayerPreferences();
    try {
      saved = await PlayerPreferences.read(widget.core);
    } catch (_) {
      // The defaults are usable if Android cannot read the preferences.
    }
    if (mounted) setState(() => preferences = saved);
  }

  void showSaveError() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Не удалось сохранить настройки плеера')),
    );
  }

  Future<void> savePreferences(PlayerPreferences next) async {
    final previous = preferences!;
    setState(() {
      preferences = next;
      savingPreferences = true;
    });
    try {
      await next.save(widget.core, previous);
    } catch (_) {
      if (mounted) {
        setState(() => preferences = previous);
        showSaveError();
      }
    } finally {
      if (mounted) setState(() => savingPreferences = false);
    }
  }

  Future<void> saveBuffer(int seconds) async {
    if (seconds == preferences?.bufferSeconds) {
      setState(() => bufferDraft = null);
      return;
    }
    setState(() {
      bufferDraft = seconds;
      savingBuffer = true;
    });
    try {
      await PlayerPreferences.update(widget.core, {'bufferSeconds': seconds});
      if (mounted)
        setState(
          () => preferences = preferences?.copyWith(bufferSeconds: seconds),
        );
    } catch (_) {
      if (mounted) showSaveError();
    } finally {
      if (mounted) {
        setState(() {
          bufferDraft = null;
          savingBuffer = false;
        });
      }
    }
  }

  Future<T?> choose<T>(String title, Map<T, String> options, T selected) =>
      showDialog<T>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final option in options.entries)
              ListTile(
                title: Text(option.value),
                selected: option.key == selected,
                trailing: option.key == selected
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, option.key),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final current = preferences;
    final buffer = bufferDraft ?? current?.bufferSeconds;
    return Scaffold(
      appBar: const PageHeader('Настройки плеера'),
      body: ListView(
        children: [
          if (current != null) ...[
            SwitchListTile(
              title: const Text('Автопереход к следующей серии'),
              value: current.autoNext,
              onChanged: savingPreferences
                  ? null
                  : (value) =>
                        savePreferences(current.copyWith(autoNext: value)),
            ),
            ListTile(
              title: const Text('Пропуск опенинга'),
              subtitle: Text(current.opening.label),
              trailing: const Icon(Icons.chevron_right),
              onTap: savingPreferences
                  ? null
                  : () async {
                      final value = await choose('Пропуск опенинга', {
                        for (final mode in OpeningSkipMode.values)
                          mode: mode.label,
                      }, current.opening);
                      if (mounted &&
                          value != null &&
                          value != current.opening) {
                        await savePreferences(current.copyWith(opening: value));
                      }
                    },
            ),
            ListTile(
              title: const Text('Перемотка двойным тапом'),
              subtitle: Text('${current.seekSeconds} с'),
              trailing: const Icon(Icons.chevron_right),
              onTap: savingPreferences
                  ? null
                  : () async {
                      final value = await choose('Перемотка двойным тапом', {
                        for (final step in PlayerPreferences.seekSteps)
                          step: '$step с',
                      }, current.seekSeconds);
                      if (mounted &&
                          value != null &&
                          value != current.seekSeconds) {
                        await savePreferences(
                          current.copyWith(seekSeconds: value),
                        );
                      }
                    },
            ),
          ],
          if (buffer != null)
            VideoBufferSetting(
              seconds: buffer,
              onChanged: savingBuffer
                  ? null
                  : (value) => setState(() => bufferDraft = value),
              onChangeEnd: saveBuffer,
            ),
        ],
      ),
    );
  }
}
