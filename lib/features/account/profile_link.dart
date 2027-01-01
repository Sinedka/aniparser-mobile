const profileBase = 'https://aniparser.site/profile/#';
final profileIdPattern = RegExp(r'^[a-f0-9]{32}$');

String? parseProfileLink(String raw) {
  final text = raw.trim();
  if (!text.startsWith(profileBase)) return null;
  final id = text.substring(profileBase.length);
  return profileIdPattern.hasMatch(id) ? id : null;
}
