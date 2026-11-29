import '../core/core_api.dart';

RecordData card(RecordData item) => {...item, ...?item['anime'] as RecordData?};
String titleOf(RecordData item) =>
    item['title'] as String? ?? 'Аниме №${item['anime_id']}';
