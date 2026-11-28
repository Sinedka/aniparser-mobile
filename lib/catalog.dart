import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'player.dart';
import 'core.dart';
import 'main.dart' show PageHeader;

const groups = {
  'history': 'История',
  'favorites': 'Избранное',
  'watching': 'Смотрю',
  'planned': 'В планах',
  'completed': 'Просмотрено',
  'dropped': 'Брошено',
};

// Re-read local collections after a successful core mutation.
final libraryRevision = ValueNotifier(0);

class Query extends StatefulWidget {
  const Query(this.load, this.render, {super.key});
  final Future<dynamic> Function() load;
  final Widget Function(dynamic) render;
  @override
  State<Query> createState() => _QueryState();
}

class _QueryState extends State<Query> {
  late Future<dynamic> result = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: result,
    builder: (_, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return const Center(child: CircularProgressIndicator());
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

class Home extends StatelessWidget {
  const Home(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('home'),
    padding: const EdgeInsets.all(16),
    children: [
      Shelf('Продолжить просмотр', '/library?tab=history', core, history: true),
      Shelf('Онгоинги', '/schedule', core),
    ],
  );
}

class Shelf extends StatelessWidget {
  const Shelf(
    this.title,
    this.route,
    this.core, {
    super.key,
    this.history = false,
  });
  final String title, route;
  final CoreCall core;
  final bool history;
  @override
  Widget build(BuildContext context) {
    Widget items(int revision) => Query(
      key: ValueKey(revision),
      () => history
          ? core('collection', {'collection': 'history'})
          : core('search', {'status': 'ongoing', 'sort': 'views'}),
      (data) {
        final list = rows(data);
        if (history && list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, route),
                  child: const Text('Все'),
                ),
              ],
            ),
            if (list.isEmpty)
              const Text('Нет онгоингов')
            else
              SizedBox(
                height: 170 + MediaQuery.textScalerOf(context).scale(16) * 4.5,
                child: ListView.separated(
                  key: PageStorageKey(title),
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) =>
                      SizedBox(width: 110, child: PosterCard(card(list[i]))),
                ),
              ),
          ],
        );
      },
    );
    return history
        ? ValueListenableBuilder(
            valueListenable: libraryRevision,
            builder: (_, v, _) => items(v),
          )
        : items(0);
  }
}

List<RecordData> rows(dynamic data) => (data as List).cast<RecordData>();
RecordData card(RecordData item) => {...item, ...?item['anime'] as RecordData?};
String titleOf(RecordData item) =>
    item['title'] as String? ?? 'Аниме №${item['anime_id']}';

class Cover extends StatelessWidget {
  const Cover(this.item, {super.key});
  final RecordData item;
  @override
  Widget build(BuildContext context) {
    final image = item['poster'] as RecordData?;
    final url = ['huge', 'big', 'medium', 'small']
        .map((k) => image?[k])
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    const fallback = ColoredBox(
      color: Color(0xff1f1f1f),
      child: Center(child: Icon(Icons.movie_outlined)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: AspectRatio(
        aspectRatio: 5 / 7,
        child: url == null
            ? fallback
            : Image.network(
                url.startsWith('//') ? 'https:$url' : url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class PosterCard extends StatelessWidget {
  const PosterCard(this.item, {super.key});
  final RecordData item;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Cover(item),
        const SizedBox(height: 4),
        Text(titleOf(item), maxLines: 2, overflow: TextOverflow.ellipsis),
        if (item['save_data']?['episode'] != null)
          Text('Серия ${item['save_data']['episode']}', maxLines: 1)
        else if (item['anime_status']?['title'] != null)
          Text(
            item['anime_status']['title'],
            maxLines: 1,
            style: Theme.of(context).textTheme.labelMedium,
          ),
      ],
    ),
  );
}

class Search extends StatefulWidget {
  const Search(this.core, {super.key});
  final CoreCall core;
  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  Timer? debounce;
  String query = '';
  String sort = '';
  int rating = 0, offset = 0;

  void submit(String value) {
    debounce?.cancel();
    final text = value.trim();
    if (query != text)
      setState(() {
        query = text;
        offset = 0;
      });
  }

  Future<void> filters() async {
    var selectedSort = sort;
    var minimum = rating;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Сортировка',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final entry in const {
                      '': 'По умолчанию',
                      'rating': 'Рейтинг',
                      'year': 'Год',
                      'title': 'Название',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: selectedSort == entry.key,
                        onSelected: (_) =>
                            refresh(() => selectedSort = entry.key),
                      ),
                  ],
                ),
                Text('Минимальный рейтинг · $minimum'),
                Slider(
                  value: minimum.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  onChanged: (v) => refresh(() => minimum = v.round()),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Применить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (apply == true && mounted)
      setState(() {
        sort = selectedSort;
        rating = minimum;
        offset = 0;
      });
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Название аниме',
            suffixIcon: IconButton(
              tooltip: 'Фильтры',
              onPressed: filters,
              icon: const Icon(Icons.tune),
            ),
          ),
          onChanged: (value) {
            debounce?.cancel();
            debounce = Timer(
              const Duration(milliseconds: 350),
              () => submit(value),
            );
          },
          onSubmitted: submit,
        ),
      ),
      if (query.isNotEmpty)
        Expanded(
          child: Query(
            key: ValueKey((query, sort, rating, offset)),
            () => widget.core('search', {
              'query': query,
              'offset': offset,
              if (sort.isNotEmpty) 'sort': sort,
              if (rating > 0) 'min_rating': rating,
            }),
            (data) => Column(
              children: [
                Expanded(child: CardList(rows(data))),
                if (offset > 0 || rows(data).length == 50)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: offset > 0
                            ? () => setState(() => offset -= 50)
                            : null,
                        child: const Text('Назад'),
                      ),
                      TextButton(
                        onPressed: rows(data).length == 50
                            ? () => setState(() => offset += 50)
                            : null,
                        child: const Text('Далее'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class LibraryPage extends StatefulWidget {
  const LibraryPage(this.core, this.initial, {super.key});
  final CoreCall core;
  final String initial;
  @override
  State<LibraryPage> createState() => _LibraryState();
}

class _LibraryState extends State<LibraryPage> {
  late String group = groups.containsKey(widget.initial)
      ? widget.initial
      : 'history';
  int offset = 0;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            for (final entry in groups.entries)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: group == entry.key,
                  onSelected: (_) => setState(() {
                    group = entry.key;
                    offset = 0;
                  }),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: ValueListenableBuilder(
          valueListenable: libraryRevision,
          builder: (_, revision, _) => Query(
            key: ValueKey('$group-$offset-$revision'),
            () => widget.core('collection', {
              'collection': group,
              'offset': offset,
            }),
            (data) => Column(
              children: [
                Expanded(
                  child: CardList(
                    rows(data).map(card).toList(),
                    key: PageStorageKey('$group-$offset'),
                  ),
                ),
                if (offset > 0 || rows(data).length == 50)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: offset > 0
                            ? () => setState(() => offset -= 50)
                            : null,
                        child: const Text('Назад'),
                      ),
                      TextButton(
                        onPressed: rows(data).length == 50
                            ? () => setState(() => offset += 50)
                            : null,
                        child: const Text('Далее'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class CardList extends StatelessWidget {
  const CardList(this.items, {super.key});
  final List<RecordData> items;
  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const Center(child: Text('Пока пусто'))
      : ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) => ListTile(
            leading: Cover(items[i]),
            title: Text(titleOf(items[i])),
            subtitle: items[i]['save_data'] == null
                ? null
                : Text(
                    'Серия ${items[i]['save_data']['episode']} · ${Duration(seconds: items[i]['save_data']['time'] ?? 0).inMinutes} мин',
                  ),
            onTap: () =>
                Navigator.pushNamed(context, '/anime/${items[i]['anime_id']}'),
          ),
        );
}

String date(dynamic timestamp, {bool day = false}) {
  if (timestamp is! int || timestamp <= 0 || timestamp > 8640000000000)
    return day ? 'Без даты' : '—';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
  String pad(int n) => n.toString().padLeft(2, '0');
  final d = '${pad(dt.day)}.${pad(dt.month)}.${dt.year}';
  return day ? d : '$d ${pad(dt.hour)}:${pad(dt.minute)}';
}

class Schedule extends StatelessWidget {
  const Schedule(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Расписание'),
    body: Query(() => core('feed', {}), (data) {
      int sortTime(RecordData r) {
        final t = r['episodes']?['next_date'] as int?;
        return t != null && t > 0 ? t : 9000000000000;
      }

      final items = rows(data).toList()
        ..sort((a, b) => sortTime(a).compareTo(sortTime(b)));
      if (items.isEmpty) return const Center(child: Text('Расписание пусто'));
      String? prev;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: items.map((item) {
          final ep = item['episodes'] as RecordData;
          final day = date(ep['next_date'], day: true);
          final header = prev != day;
          prev = day;
          String count(dynamic n) => n is int && n > 0 ? '$n' : '?';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (header)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    day,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              Card(
                child: ListTile(
                  leading: Cover(item),
                  title: Text(titleOf(item)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((item['description'] as String?)?.isNotEmpty == true)
                        Text(
                          item['description'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        'Серии ${count(ep['aired'])} / ${count(ep['count'])}\nСлед. серия  ${date(ep['next_date'])}\nПрош. серия  ${date(ep['prev_date'])}',
                      ),
                    ],
                  ),
                  onTap: () => Navigator.pushNamed(
                    context,
                    '/anime/${item['anime_id']}',
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      );
    }),
  );
}

class Details extends StatefulWidget {
  const Details(this.core, this.id, {super.key});
  final CoreCall core;
  final int id;
  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  int revision = 0;
  bool busy = false;
  Future<void> change(String group, bool add) async {
    setState(() => busy = true);
    try {
      await widget.core('change', {
        'collection': group,
        'add': add,
        'id': widget.id,
      });
      libraryRevision.value++;
      if (mounted) setState(() => revision++);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Об аниме'),
    body: Query(
      key: ValueKey(revision),
      () => widget.core('details', {'id': widget.id}),
      (data) {
        final anime = data as RecordData;
        const statuses = {
          1: 'planned',
          2: 'watching',
          3: 'completed',
          5: 'dropped',
        };
        final active = statuses[anime['status']];
        final alias = anime['remote_ids']?['anilibria_alias'];
        final metadata = [
          anime['type']?['name'],
          if ((anime['year'] ?? 0) > 0) anime['year'],
          anime['anime_status']?['title'],
          if ((anime['rating']?['average'] ?? 0) > 0)
            '★ ${(anime['rating']['average'] as num).toStringAsFixed(1)}',
        ].where((v) => v != null && v != '').join(' · ');
        final genres = rows(anime['genres'] ?? [])
            .map((g) => g['title'])
            .whereType<String>()
            .join(', ');
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(width: 140, child: Cover(anime)),
            ),
            const SizedBox(height: 12),
            Text(
              titleOf(anime),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (metadata.isNotEmpty) Text(metadata),
            if (genres.isNotEmpty) Text(genres),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: Text(
                anime['save_data'] == null ? 'Смотреть' : 'Продолжить просмотр',
              ),
              onPressed:
                  rows(anime['players']).isEmpty &&
                      (alias == null || alias == '')
                  ? null
                  : () async {
                      await openPlayer(context, widget.core, anime);
                      if (mounted) setState(() => revision++);
                    },
            ),
            FilterChip(
              label: const Text('Избранное'),
              selected: anime['favorite'] == true,
              onSelected: busy ? null : (v) => change('favorites', v),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final group in statuses.values)
                  ChoiceChip(
                    label: Text(groups[group]!),
                    selected: active == group,
                    onSelected: busy ? null : (v) => change(group, v),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(anime['description'] ?? ''),
            if (rows(anime['viewing_order'] ?? []).isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Порядок просмотра',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final related in rows(anime['viewing_order']))
                ListTile(
                  title: Text(titleOf(related)),
                  onTap:
                      related['anime_id'] == widget.id ||
                          (related['anime_id'] ?? 0) <= 0
                      ? null
                      : () => Navigator.pushNamed(
                          context,
                          '/anime/${related['anime_id']}',
                        ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
