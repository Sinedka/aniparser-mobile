import 'package:material_ui/material_ui.dart';

const green = Color(0xff1ed760);
const background = Color(0xff0b0b0b);
const panel = Color(0xff111111);

final appTheme = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: background,
  colorScheme: const ColorScheme.dark(
    primary: green,
    secondary: green,
    surface: panel,
    onSurface: Color(0xfff5f5f5),
  ),
  cardColor: const Color(0xff141414),
  appBarTheme: const AppBarTheme(backgroundColor: panel, centerTitle: true),
);
