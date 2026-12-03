import 'package:material_ui/material_ui.dart';

class _Block extends StatelessWidget {
  const _Block({this.width, this.height});
  final double? width, height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: const Color(0xff1f1f1f),
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

class PosterSkeleton extends StatelessWidget {
  const PosterSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      AspectRatio(aspectRatio: 5 / 7, child: _Block()),
      SizedBox(height: 8),
      _Block(width: 92, height: 12),
      SizedBox(height: 6),
      _Block(width: 60, height: 10),
    ],
  );
}

class RowSkeleton extends StatelessWidget {
  const RowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const ListTile(
    leading: AspectRatio(aspectRatio: 5 / 7, child: _Block()),
    title: Align(
      alignment: Alignment.centerLeft,
      child: _Block(width: 180, height: 14),
    ),
    subtitle: Align(
      alignment: Alignment.centerLeft,
      child: _Block(width: 100, height: 10),
    ),
  );
}

class DetailsSkeleton extends StatelessWidget {
  const DetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: const [
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(width: 140, child: PosterSkeleton()),
      ),
      SizedBox(height: 20),
      _Block(height: 40),
      SizedBox(height: 16),
      _Block(height: 12),
    ],
  );
}
