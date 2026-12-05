import 'package:material_ui/material_ui.dart';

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
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: SizedBox(
      width: 280,
      height: double.infinity,
      child: Material(
        color: const Color(0xff141414),
        child: SafeArea(
          child: Column(
            children: [
              for (final item in [header, ...shortcuts])
                SizedBox(height: _rowHeight, child: item),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => _ChoiceList(
                    key: ValueKey((
                      selected,
                      labels.length,
                      constraints.maxHeight,
                    )),
                    labels: labels,
                    selected: selected,
                    onSelect: onSelect,
                    viewport: constraints.maxHeight,
                    headerHeight: _rowHeight * (shortcuts.length + 1),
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

class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.viewport,
    required this.headerHeight,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double viewport, headerHeight;

  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  late final ScrollController controller;
  EdgeInsets padding = EdgeInsets.zero;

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
      final maxOffset = contentHeight - viewport;
      final top = desired < 0 ? -desired : 0.0;
      final bottom = desired > maxOffset ? desired - maxOffset : 0.0;
      padding = EdgeInsets.only(top: top, bottom: bottom);
      offset = desired + top;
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
    padding: padding,
    itemCount: widget.labels.length,
    itemExtent: _rowHeight,
    itemBuilder: (context, index) {
      final selected = index == widget.selected;
      return ListTile(
        title: Text(
          widget.labels[index],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        selected: selected,
        trailing: selected ? const Icon(Icons.check) : null,
        onTap: () => widget.onSelect(index),
      );
    },
  );
}
