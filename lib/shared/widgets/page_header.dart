import 'package:material_ui/material_ui.dart';

class PageHeader extends StatelessWidget implements PreferredSizeWidget {
  const PageHeader(this.title, {super.key});
  final String title;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) => AppBar(
    flexibleSpace: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary.withValues(alpha: .085),
            Colors.transparent,
          ],
        ),
      ),
    ),
    title: Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: MediaQuery.textScalerOf(context).scale(20) > 24
          ? const TextStyle(fontSize: 16, height: 1.1)
          : null,
    ),
  );
}
