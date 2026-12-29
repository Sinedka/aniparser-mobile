import 'package:material_ui/material_ui.dart';

const green = Color(0xff1ed760);
const background = Color(0xff0b0b0b);
const panel = Color(0xff111111);
const _card = Color(0xff141414);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
);
const _input = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(14)),
  borderSide: BorderSide.none,
);

final appTheme = ThemeData(
  brightness: Brightness.dark,
  pageTransitionsTheme: PageTransitionsTheme(
    builders: {
      ...const PageTransitionsTheme().builders,
      TargetPlatform.android: const _DepthTransition(),
    },
  ),
  scaffoldBackgroundColor: background,
  colorScheme: const ColorScheme.dark(
    primary: green,
    onPrimary: background,
    secondary: green,
    onSecondary: background,
    surface: panel,
    onSurfaceVariant: Colors.white70,
    onSurface: Color(0xfff5f5f5),
  ),
  cardColor: _card,
  cardTheme: const CardThemeData(color: _card, elevation: 0, shape: _shape),
  appBarTheme: const AppBarTheme(
    backgroundColor: panel,
    centerTitle: true,
    scrolledUnderElevation: 0,
  ),
  navigationBarTheme: NavigationBarThemeData(
    height: 68,
    backgroundColor: panel,
    elevation: 0,
    iconTheme: WidgetStateProperty.resolveWith(
      (states) => IconThemeData(
        color: states.contains(WidgetState.selected) ? green : Colors.white70,
      ),
    ),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: states.contains(WidgetState.selected) ? green : Colors.white70,
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationThemeData(
    filled: true,
    fillColor: Colors.white.withValues(alpha: .055),
    border: _input,
    enabledBorder: _input,
    focusedBorder: _input.copyWith(
      borderSide: const BorderSide(color: green, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  ),
  dividerTheme: DividerThemeData(
    color: Colors.white.withValues(alpha: .12),
    thickness: 1,
  ),
  chipTheme: ChipThemeData(
    backgroundColor: _card,
    selectedColor: green,
    checkmarkColor: background,
    side: BorderSide(color: Colors.white.withValues(alpha: .12)),
    shape: const StadiumBorder(),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(48, 48),
      shape: _shape,
    ),
  ),
  progressIndicatorTheme: ProgressIndicatorThemeData(
    color: green,
    linearTrackColor: Colors.white.withValues(alpha: .14),
  ),
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  bottomSheetTheme: const BottomSheetThemeData(backgroundColor: panel),
);

// Keep Android's predictive back gesture and let the next page settle into place.
class _DepthTransition extends PredictiveBackPageTransitionsBuilder {
  const _DepthTransition();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return super.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      ScaleTransition(
        scale: animation
            .drive(CurveTween(curve: Curves.easeOutCubic))
            .drive(Tween(begin: .965, end: 1.0)),
        child: child,
      ),
    );
  }
}
