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
  // Functional Brand Accents (used strictly for semantic status cues)
  static const Color ytRed = Color(0xFFFF0000);
  static const Color waGreen = Color(0xFF25D366);
  static const Color tgBlue = Color(0xFF0088CC);

  // Backward-compatible primary gradient (subtle monochrome-accented surface)
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF1F1F23), Color(0xFF121214)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light Mode Palette (Pure White Minimal)
  static const Color lightScaffold = Color(0xFFFFFFFF);
  static const Color lightCardSurface = Color(0xFFF4F5F7);
  static const Color lightBorder = Color(0xFFE5E7EB);
  static const Color lightPrimaryText = Color(0xFF000000);
  static const Color lightSecondaryText = Color(0xFF6B7280);
  static const Color lightInnerFill = Color(0xFFFFFFFF);

  // Dark Mode Palette (Pitch Black AMOLED — Matches Figma)
  static const Color darkScaffold = Color(0xFF000000);
  static const Color darkCardSurface = Color(0xFF121214);
  static const Color darkBorder = Color(0xFF222226);
  static const Color darkPrimaryText = Color(0xFFFFFFFF);
  static const Color darkSecondaryText = Color(0xFF8E8E93);
  static const Color darkInnerFill = Color(0xFF09090B);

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

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? darkPrimaryText : lightPrimaryText;

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? darkSecondaryText : lightSecondaryText;

  static Color pillPrimaryBg(BuildContext context) =>
      isDark(context) ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

  static Color pillPrimaryFg(BuildContext context) =>
      isDark(context) ? const Color(0xFF000000) : const Color(0xFFFFFFFF);

  // Complete Material 3 Light Theme
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: lightScaffold,
      cardColor: lightCardSurface,
      dividerColor: lightBorder,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF000000),
        onPrimary: Colors.white,
        secondary: tgBlue,
        onSecondary: Colors.white,
        error: ytRed,
        onError: Colors.white,
        surface: lightCardSurface,
        onSurface: lightPrimaryText,
        outline: lightBorder,
        surfaceContainerHighest: lightInnerFill,
        onSurfaceVariant: lightSecondaryText,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: lightScaffold,
        foregroundColor: lightPrimaryText,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: lightScaffold),
    );
  }

  // Complete Material 3 Dark Theme (Pitch Black AMOLED)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkScaffold,
      cardColor: darkCardSurface,
      dividerColor: darkBorder,
      colorScheme: const ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFFFFFFF),
        onPrimary: Color(0xFF000000),
        secondary: tgBlue,
        onSecondary: Colors.white,
        error: ytRed,
        onError: Colors.white,
        surface: darkCardSurface,
        onSurface: darkPrimaryText,
        outline: darkBorder,
        surfaceContainerHighest: darkInnerFill,
        onSurfaceVariant: darkSecondaryText,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkScaffold,
        foregroundColor: darkPrimaryText,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: darkCardSurface),
    );
  }
}
