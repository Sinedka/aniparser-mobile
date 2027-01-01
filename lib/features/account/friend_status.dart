import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'profile_editor.dart';

bool isOnline(RecordData person) => switch (person['presence']?['state']) {
  'online' || 'watching' => true,
  _ => false,
};

// Preserve the server's order within each group.
List<RecordData> orderedFriends(Iterable<RecordData> people) {
  final friends = people.where((p) => p['state'] == 'friend');
  return [...friends.where(isOnline), ...friends.where((p) => !isOnline(p))];
}

class FriendStatus extends StatelessWidget {
  const FriendStatus(this.person, {super.key});
  final RecordData person;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presence = person['presence'];
    final title = presence?['title'] as String? ?? '';
    final (icon, label) = switch (presence?['state']) {
      'watching' => (
        Icons.play_circle_fill_rounded,
        title.isEmpty ? 'Смотрит аниме' : 'Смотрит · $title',
      ),
      'online' => (Icons.circle, 'В сети'),
      'offline' => (Icons.circle, 'Не в сети'),
      'hidden' => (Icons.lock_outline, 'Статус скрыт'),
      _ => (Icons.help_outline, 'Статус недоступен'),
    };
    final color = isOnline(person)
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(icon, size: icon == Icons.circle ? 8 : 14, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class FriendTile extends StatelessWidget {
  const FriendTile(
    this.person, {
    super.key,
    required this.onTap,
    this.trailing,
    this.compact = false,
  });
  final RecordData person;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final name = person['display_name'] as String;
    final avatar = person['avatar'] as String? ?? '';
    return ListTile(
      dense: compact,
      leading: avatar.isNotEmpty
          ? profileAvatar(context, avatar, radius: 20)
          : CircleAvatar(
              radius: 20,
              child: Text(
                name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              ),
            ),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact)
            Text(
              '@${person["username"]}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (person['state'] == 'friend') FriendStatus(person),
        ],
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
