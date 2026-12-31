String accountDate(int? t, {String fallback = 'Нет данных'}) {
  if (t == null || t == 0) return fallback;
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} · ${two(d.hour)}:${two(d.minute)}';
}
