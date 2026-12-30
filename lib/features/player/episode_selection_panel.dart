import 'package:material_ui/material_ui.dart';

import 'player_panel.dart';

const _rowHeight = 52.0;

class EpisodeSelectionPanel extends StatelessWidget {
  const EpisodeSelectionPanel({
    super.key,
    required this.header,
    this.shortcuts = const [],
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final Widget header;
  final List<Widget> shortcuts;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => PlayerPanel(
    header: header,
    child: LayoutBuilder(
      builder: (context, box) {
        final shortcutsHeight = shortcuts.isEmpty
            ? 0.0
            : box.maxHeight < 158
            ? 52.0
            : 78.0;
        final viewport = (box.maxHeight - shortcutsHeight).clamp(
          0.0,
          box.maxHeight,
        );
        return Column(
          children: [
            if (shortcuts.isNotEmpty)
              SizedBox(
                height: shortcutsHeight,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: shortcutsHeight == 52 ? 2 : 9,
                  ),
                  child: Row(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, shortcut) in shortcuts.indexed)
                        Expanded(flex: index == 0 ? 4 : 6, child: shortcut),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: _ChoiceList(
                key: ValueKey((selected, labels.length, viewport)),
                labels: labels,
                selected: selected,
                onSelect: onSelect,
                viewport: viewport,
                headerHeight: 57 + shortcutsHeight,
                episodes: shortcuts.isNotEmpty,
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.viewport,
    required this.headerHeight,
    required this.episodes,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double viewport, headerHeight;
  final bool episodes;

  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  late final ScrollController controller;

  @override
  void initState() {
    super.initState();
    final viewport = widget.viewport;
    final contentHeight = widget.labels.length * _rowHeight;
    var offset = 0.0;
    if (contentHeight > viewport && viewport >= _rowHeight) {
      final center = ((viewport - widget.headerHeight) / 2).clamp(
        _rowHeight / 2,
        viewport - _rowHeight / 2,
      );
      final desired = (widget.selected + 0.5) * _rowHeight - center;
      // Keep the current row near the centre without padding the ends
      // with empty rows that push neighbouring episodes off screen.
      offset = desired.clamp(0.0, contentHeight - viewport);
    }
    controller = ScrollController(
      initialScrollOffset: offset,
      keepScrollOffset: false,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: controller,
    padding: EdgeInsets.zero,
    itemCount: widget.labels.length,
    itemExtent: _rowHeight,
    itemBuilder: (context, index) {
      final selected = index == widget.selected;
      return PanelChoice(
        widget.labels[index],
        selected: selected,
        episode: widget.episodes,
        onTap: () => widget.onSelect(index),
      );
    },
  );
}
