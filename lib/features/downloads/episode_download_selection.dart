import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../player/playback_sources.dart';
import 'download_queue.dart';

typedef DownloadSelection = ({
  RecordData anime,
  String player,
  String dubber,
  List<String> episodes,
});

class EpisodeDownloadSelection extends StatefulWidget {
  const EpisodeDownloadSelection(this.selection, {super.key});

  final DownloadSelection selection;

  @override
  State<EpisodeDownloadSelection> createState() =>
      _EpisodeDownloadSelectionState();
}

class _EpisodeDownloadSelectionState extends State<EpisodeDownloadSelection>
    with AutomaticKeepAliveClientMixin {
  static const maxEpisodesPerJob = 1000;
  final selected = <String>{};
  bool sequential = false;
  bool submitting = false;
  String? error;

  @override
  bool get wantKeepAlive => true;

  Map<String, String> _statuses(DownloadQueue queue) {
    final selection = widget.selection;
    final id = selection.anime['anime_id'] as int;
    return {
      for (final job in queue.jobs)
        if (job.anime['anime_id'] == id &&
            job.player == selection.player &&
            job.dubber == selection.dubber)
          for (var i = 0; i < job.episodes.length; i++)
            if (job.hasPending &&
                !{'failed', 'cancelled'}.contains(job.progress[i].state))
              job.episodes[i]: job.progress[i].state == 'paused'
                  ? 'На паузе'
                  : 'В очереди',
      for (final file in queue.forAnime(id))
        if (file['player'] == selection.player &&
            file['dubber'] == selection.dubber)
          file['episode'] as String: 'Скачана',
    };
  }

  Future<void> _range(List<String> available) async {
    final ordered = [...available]..sort(compareEpisodeNumbers);
    var start = 0;
    var end = ordered.length - 1;
    final range = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Диапазон серий'),
          content: Row(
            children: [
              for (final first in [true, false])
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: ValueKey((first, first ? start : end)),
                    initialValue: first ? start : end,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: first ? 'От' : 'До'),
                    menuMaxHeight: 300,
                    items: [
                      for (var i = 0; i < ordered.length; i++)
                        DropdownMenuItem(value: i, child: Text(ordered[i])),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      update(() {
                        if (first) {
                          start = value;
                          if (end < start) end = start;
                        } else {
                          end = value;
                          if (start > end) start = end;
                        }
                      });
                    },
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Назад'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, ordered.sublist(start, end + 1)),
              child: Text('Добавить (${end - start + 1})'),
            ),
          ],
        ),
      ),
    );
    if (mounted && range != null) setState(() => selected.addAll(range));
  }

  Future<void> _submit() async {
    if (submitting || selected.isEmpty) return;
    final queue = DownloadScope.of(context)!;
    final tabs = DefaultTabController.of(context);
    final selection = widget.selection;
    final statuses = _statuses(queue);
    final episodes = selection.episodes
        .where((n) => selected.contains(n) && !statuses.containsKey(n))
        .toList();
    if (episodes.isEmpty) return;
    if (sequential) episodes.sort(compareEpisodeNumbers);
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      for (var start = 0; start < episodes.length; start += maxEpisodesPerJob) {
        final batch = episodes.skip(start).take(maxEpisodesPerJob).toList();
        await queue.enqueue(
          selection.anime,
          selection.player,
          selection.dubber,
          batch,
          sequential: sequential,
        );
        if (mounted) setState(() => selected.removeAll(batch));
      }
      if (mounted) {
        tabs.animateTo(1);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Серии добавлены в очередь')),
        );
      }
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failureMessage(
            failure,
            'Не удалось добавить серии в очередь. Повторите попытку.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final selection = widget.selection;
    final statuses = _statuses(DownloadScope.of(context)!);
    final available = selection.episodes
        .where((n) => !statuses.containsKey(n))
        .toList();
    final count = available.where(selected.contains).length;
    final allSelected = count > 0 && count == available.length;
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: selection.episodes.length + 1,
            itemBuilder: (_, index) {
              if (index == 0)
                return Column(
                  children: [
                    ListTile(
                      title: Text('${selection.anime['title']}'),
                      subtitle: Text(
                        '${selection.player} · ${selection.dubber}',
                      ),
                      trailing: available.length < 2
                          ? null
                          : TextButton.icon(
                              icon: const Icon(Icons.linear_scale),
                              label: const Text('Диапазон'),
                              onPressed: submitting
                                  ? null
                                  : () => _range(available),
                            ),
                    ),
                    CheckboxListTile(
                      title: const Text('Выбрать все'),
                      tristate: true,
                      value: allSelected ? true : (count == 0 ? false : null),
                      onChanged: submitting || available.isEmpty
                          ? null
                          : (_) => setState(() {
                              if (allSelected) {
                                selected.clear();
                              } else {
                                selected.addAll(available);
                              }
                            }),
                    ),
                    CheckboxListTile(
                      title: const Text('Скачивать по порядку просмотра'),
                      subtitle: const Text(
                        'Первая серия получает приоритет, ещё две скачиваются в фоне',
                      ),
                      value: sequential,
                      onChanged: submitting
                          ? null
                          : (value) =>
                                setState(() => sequential = value ?? false),
                    ),
                    const Divider(height: 1),
                  ],
                );
              final number = selection.episodes[index - 1];
              return CheckboxListTile(
                title: Text('Серия $number'),
                secondary: statuses[number] == null
                    ? null
                    : Text(statuses[number]!),
                value:
                    selected.contains(number) && !statuses.containsKey(number),
                onChanged: submitting || statuses.containsKey(number)
                    ? null
                    : (checked) => setState(() {
                        if (checked == true) {
                          selected.add(number);
                        } else {
                          selected.remove(number);
                        }
                      }),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: submitting || count == 0 ? null : _submit,
                icon: const Icon(Icons.download_outlined),
                label: Text(
                  submitting
                      ? 'Добавляем в очередь…'
                      : available.isEmpty
                      ? 'Все серии скачаны или в очереди'
                      : 'Скачать ($count)',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
