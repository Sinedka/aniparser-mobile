import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// Clip before filtering so the GPU only samples the visible panel.
class FrostedPanel extends StatelessWidget {
  const FrostedPanel({
    super.key,
    required this.child,
    this.radius = BorderRadius.zero,
  });
  final Widget child;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final opaque =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: !opaque,
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: colors.onSurface.withValues(alpha: .10)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  colors.primary.withValues(alpha: .06),
                  colors.surface,
                ).withValues(alpha: opaque ? 1 : .88),
                colors.surface.withValues(alpha: opaque ? 1 : .90),
              ],
            ),
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// Restart the entrance without replacing the subtree and its scroll positions.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.revision,
    this.offset = const Offset(0, 12),
  });
  final Widget child;
  final Object? revision;
  final Offset offset;
  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool? _disabled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled) {
      _controller.value = 1;
    } else if (_disabled == null) {
      _controller.forward();
    }
    _disabled = disabled;
  }

  @override
  void didUpdateWidget(Entrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision && _disabled == false)
      _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (_, child) {
      final progress = Curves.easeOutCubic.transform(_controller.value);
      return Transform.translate(
        offset: widget.offset * (1 - progress),
        child: Opacity(opacity: progress, child: child),
      );
    },
  );
}

class AmbientSurface extends StatelessWidget {
  const AmbientSurface({
    super.key,
    required this.child,
    this.alignment = Alignment.topLeft,
  });
  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: alignment,
          radius: 1.12,
          colors: [
            accent.withValues(alpha: .17),
            accent.withValues(alpha: .045),
            accent.withValues(alpha: 0),
          ],
          stops: const [0, .54, 1],
        ),
      ),
      child: child,
    );
  }
}
