import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/widgets/effects.dart';

class PlayerPanel extends StatelessWidget {
  const PlayerPanel({super.key, required this.header, required this.child});
  final Widget header, child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: SafeArea(
      minimum: const EdgeInsets.all(8),
      child: SizedBox(
        width: 356,
        height: double.infinity,
        child: FrostedPanel(
          radius: BorderRadius.circular(22),
          child: Column(
            children: [
              SizedBox(height: 56, child: header),
              const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: Colors.white12,
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    ),
  );
}

class PanelHeader extends StatelessWidget {
  const PanelHeader(
    this.title, {
    super.key,
    required this.closeLabel,
    required this.onClose,
    this.backLabel,
    this.onBack,
    this.detail,
  });
  final String title, closeLabel;
  final String? backLabel, detail;
  final VoidCallback onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: onBack == null ? 18 : 4, right: 4),
    child: Row(
      children: [
        if (onBack != null)
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: backLabel,
            onPressed: onBack,
          ),
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: title.length > 18 ? 16 : 19,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (detail != null)
          Text(
            detail!,
            style: const TextStyle(
              color: green,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        IconButton(
          tooltip: closeLabel,
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, size: 22),
        ),
      ],
    ),
  );
}

class PanelShortcut extends StatelessWidget {
  const PanelShortcut({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final IconData icon;
  final String label, value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .065),
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Tooltip(
        message: value,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Icon(icon, size: 15, color: green),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: Colors.white54,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class PanelChoice extends StatelessWidget {
  const PanelChoice(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
    this.episode = false,
  });
  final String label;
  final bool selected, episode;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 10),
    child: Material(
      color: selected ? green.withValues(alpha: .14) : Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        minTileHeight: 48,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        leading: episode
            ? Icon(
                selected
                    ? Icons.play_circle_fill_rounded
                    : Icons.play_circle_outline_rounded,
                color: selected ? green : Colors.white38,
                size: 21,
              )
            : null,
        minLeadingWidth: 20,
        horizontalTitleGap: 12,
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        selected: selected,
        selectedColor: green,
        trailing: selected
            ? const Icon(Icons.check_rounded, color: green, size: 20)
            : null,
        onTap: onTap,
      ),
    ),
  );
}

class PanelSetting extends StatelessWidget {
  const PanelSetting(
    this.label,
    this.icon, {
    super.key,
    this.value,
    this.onTap,
  });
  final String label;
  final IconData icon;
  final String? value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .065),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              color: onTap == null ? Colors.white38 : green,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: onTap == null ? Colors.white54 : Colors.white,
                  ),
                ),
                if (value != null)
                  Text(
                    value!,
                    style: const TextStyle(fontSize: 13, color: Colors.white60),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white54,
              size: 20,
            ),
        ],
      ),
    ),
  );
}
