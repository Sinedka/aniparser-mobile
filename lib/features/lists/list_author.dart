import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../account/person_page.dart';
import '../account/friend_status.dart';
import '../account/profile_editor.dart';
import 'list_api.dart';

class ListAuthor extends StatelessWidget {
  const ListAuthor(this.core, this.list, {super.key, this.compact = false});
  final CoreCall core;
  final RecordData list;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = list['profile_id'] as String?;
    final audience = list['audience'];
    final restricted = audience != null && audience != 'all';
    final (icon, label) = switch (audience) {
      'link' => (Icons.link, 'Только по ссылке'),
      'friends' => (Icons.people_outline, 'Только для друзей'),
      _ => (Icons.lock_outline, 'Только для меня'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: id == null
              ? null
              : () => showListPage<void>(context, PersonPage(core, id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                profileAvatar(
                  context,
                  list['avatar'] ?? '',
                  radius: compact ? 16 : 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        list['author'] ?? list['username'] ?? '',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!compact)
                        Text(
                          '@${list["username"]}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (list['presence'] != null) FriendStatus(list),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 19,
                  color: Colors.white54,
                ),
              ],
            ),
          ),
        ),
        if (restricted)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
