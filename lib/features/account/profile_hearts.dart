import 'package:material_ui/material_ui.dart';

class ProfileHearts extends StatelessWidget {
  const ProfileHearts(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Сердечки на вашем профиле',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.favorite_rounded, color: Color(0xfff43f5e), size: 20),
        const SizedBox(width: 5),
        Text('$count', style: Theme.of(context).textTheme.labelLarge),
      ],
    ),
  );
}
