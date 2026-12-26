import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

final ValueNotifier<ThemeMode> themeModeNotifier =
    ValueNotifier<ThemeMode>(ThemeMode.dark);

Future<void> toggleAppTheme() async {
  final newMode = themeModeNotifier.value == ThemeMode.dark
      ? ThemeMode.light
      : ThemeMode.dark;
  themeModeNotifier.value = newMode;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    'app_theme_mode',
    newMode == ThemeMode.dark ? 'dark' : 'light',
  );
}

class AppTheme {
  // Semantic Status Accents
  static const Color ytRed = Color(0xFFE11D48);
  static const Color waGreen = Color(0xFF10B981);
  static const Color tgBlue = Color(0xFF2563EB);

  // Backward-compatible gradient (monochrome tonal)
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF1C1C21), Color(0xFF0E0E11)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light Mode Palette (M3 Expressive Tonal Neutral)
  static const Color lightScaffold = Color(0xFFF6F6F8);
  static const Color lightCardSurface = Color(0xFFFFFFFF);
  static const Color lightInnerFill = Color(0xFFF1F1F5);
  static const Color lightBorder = Color(0xFFE4E4EA);
  static const Color lightPrimaryText = Color(0xFF09090B);
  static const Color lightSecondaryText = Color(0xFF63636E);

  // Dark Mode Palette (M3 Expressive Deep Charcoal / OLED)
  static const Color darkScaffold = Color(0xFF0A0A0C);
  static const Color darkCardSurface = Color(0xFF141417);
  static const Color darkInnerFill = Color(0xFF1E1E23);
  static const Color darkBorder = Color(0xFF26262C);
  static const Color darkPrimaryText = Color(0xFFF7F7F8);
  static const Color darkSecondaryText = Color(0xFF9A9AA3);

  // Context-aware color helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color scaffoldBg(BuildContext context) =>
      isDark(context) ? darkScaffold : lightScaffold;

  static Color cardBg(BuildContext context) =>
      isDark(context) ? darkCardSurface : lightCardSurface;

  static Color innerBg(BuildContext context) =>
      isDark(context) ? darkInnerFill : lightInnerFill;

  static Color borderColor(BuildContext context) =>
      isDark(context) ? darkBorder : lightBorder;

  static Color hairline(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.07)
      : Colors.black.withValues(alpha: 0.06);

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? darkPrimaryText : lightPrimaryText;

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? darkSecondaryText : lightSecondaryText;

  static Color pillPrimaryBg(BuildContext context) =>
      isDark(context) ? const Color(0xFFF7F7F8) : const Color(0xFF09090B);

  static Color pillPrimaryFg(BuildContext context) =>
      isDark(context) ? const Color(0xFF09090B) : const Color(0xFFF7F7F8);

  static Color green(BuildContext context) =>
      isDark(context) ? const Color(0xFF34D399) : const Color(0xFF059669);

  static Color amber(BuildContext context) =>
      isDark(context) ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

  static Color red(BuildContext context) =>
      isDark(context) ? const Color(0xFFFB7185) : const Color(0xFFE11D48);

  // Complete Material 3 Expressive Light Theme
  static ThemeData get lightTheme {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF09090B),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF27272A),
      onSecondary: Color(0xFFFFFFFF),
      error: Color(0xFFE11D48),
      onError: Color(0xFFFFFFFF),
      surface: lightCardSurface,
      onSurface: lightPrimaryText,
      outline: lightBorder,
      surfaceContainerHighest: lightInnerFill,
      onSurfaceVariant: lightSecondaryText,
    );
    return _buildTheme(
      scheme: scheme,
      scaffold: lightScaffold,
      card: lightCardSurface,
      inner: lightInnerFill,
      border: lightBorder,
      fg: lightPrimaryText,
      muted: lightSecondaryText,
    );
  }

  // Complete Material 3 Expressive Dark Theme
  static ThemeData get darkTheme {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFF7F7F8),
      onPrimary: Color(0xFF09090B),
      secondary: Color(0xFFD4D4D8),
      onSecondary: Color(0xFF09090B),
      error: Color(0xFFFB7185),
      onError: Color(0xFF09090B),
      surface: darkCardSurface,
      onSurface: darkPrimaryText,
      outline: darkBorder,
      surfaceContainerHighest: darkInnerFill,
      onSurfaceVariant: darkSecondaryText,
    );
    return _buildTheme(
      scheme: scheme,
      scaffold: darkScaffold,
      card: darkCardSurface,
      inner: darkInnerFill,
      border: darkBorder,
      fg: darkPrimaryText,
      muted: darkSecondaryText,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color scaffold,
    required Color card,
    required Color inner,
    required Color border,
    required Color fg,
    required Color muted,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      cardColor: card,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: border.withValues(alpha: 0.7)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: fg,
          foregroundColor: card,
          elevation: 0,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            letterSpacing: -0.1,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: fg,
          foregroundColor: card,
          elevation: 0,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          side: BorderSide(color: border),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inner,
        labelStyle: TextStyle(color: muted, fontWeight: FontWeight.w600),
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.65)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: fg, width: 1.4),
        ),
      ),
    );
  }
}