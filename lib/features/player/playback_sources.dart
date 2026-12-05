import '../../core/core_api.dart';

typedef PlaybackSelection = ({int source, int dub, int episode});

const anilibriaName = 'AniLibria';

String? anilibriaAlias(RecordData anime) =>
    anime['remote_ids']?['anilibria_alias'] as String?;

bool hasAnilibria(RecordData anime) =>
    anilibriaAlias(anime)?.isNotEmpty == true;

List<RecordData> playbackSources(RecordData anime) {
  final sources = <RecordData>[];
  for (final player in rows(anime['players'] ?? [])) {
    final dubbers = <RecordData>[];
    for (final dubber in rows(player['dubbers'] ?? [])) {
      final episodes = rows(dubber['episodes'] ?? [])
          .where((ep) => ep['number'] is String && _hasVideo(ep))
          .toList();
      if (episodes.isNotEmpty) dubbers.add({...dubber, 'episodes': episodes});
    }
    if (dubbers.isNotEmpty) sources.add({...player, 'dubbers': dubbers});
  }
  return sources;
}

bool _hasVideo(RecordData episode) {
  final qualities = episode['qualities'];
  return qualities == null
      ? (episode['iframe_url'] as String?)?.isNotEmpty == true
      : rows(qualities).any(_hasUrl);
}

bool _hasUrl(RecordData quality) =>
    (quality['url'] as String?)?.isNotEmpty == true;

Future<List<RecordData>> loadAnilibriaEpisodes(CoreCall core, int id) async {
  final data = await core('anilibria', {'id': id});
  return [
    for (final ep in rows(data['episodes'] ?? []))
      if (ep['ordinal'] != null && rows(ep['qualities'] ?? []).any(_hasUrl))
        {
          ...ep,
          'number': '${ep['ordinal']}',
          'qualities': rows(ep['qualities']).where(_hasUrl).toList(),
        },
  ];
}

RecordData anilibriaSource(List<RecordData> episodes) => {
  'name': anilibriaName,
  'dubbers': [
    {'name': anilibriaName, 'episodes': episodes},
  ],
};

int playbackIndex(List<RecordData> options, String field, Object? value) {
  final index = options.indexWhere((option) => option[field] == value);
  return index < 0 ? 0 : index;
}

int defaultPlaybackSource(List<RecordData> sources, Object? preferred) {
  final saved = sources.indexWhere((source) => source['name'] == preferred);
  if (saved >= 0) return saved;
  final kodik = sources.indexWhere(
    (source) => (source['name'] as String?)?.toLowerCase() == 'kodik',
  );
  return kodik < 0 ? 0 : kodik;
}
