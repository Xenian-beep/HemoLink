import 'package:flutter/material.dart';

/// HemoLink design tokens (files/07-UX-UI-DESIGN-SYSTEM.md).
/// Deliberately NOT an all-red app — crimson is reserved for blood-group
/// marks, primary actions and critical urgency; the canvas stays warm & calm.
abstract class DbColors {
  static const crimson = Color(0xFFC41E3A); // primary / blood / critical
  static const crimsonDark = Color(0xFF9A1730);
  static const ink = Color(0xFF1B1F23); // primary text
  static const slate = Color(0xFF5A6472); // secondary text
  static const mist = Color(0xFFF5F2EE); // warm off-white background
  static const card = Color(0xFFFFFFFF);
  static const teal = Color(0xFF0E7C7B); // success / verified
  static const amber = Color(0xFFE8A13C); // urgent / warning
  static const sky = Color(0xFF2F6DB5); // links / info
  static const line = Color(0xFFE3DED7); // hairline borders
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: DbColors.crimson,
    primary: DbColors.crimson,
    onPrimary: Colors.white,
    secondary: DbColors.teal,
    surface: DbColors.card,
    error: DbColors.crimsonDark,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: DbColors.mist,
    appBarTheme: const AppBarTheme(
      backgroundColor: DbColors.card,
      foregroundColor: DbColors.ink,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: DbColors.line)),
    ),
    cardTheme: CardThemeData(
      color: DbColors.card,
      elevation: 1,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: DbColors.line),
      ),
      margin: const EdgeInsets.symmetric(vertical: 6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: DbColors.crimson,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48), // 48dp touch target (WCAG)
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DbColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: DbColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: DbColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: DbColors.crimson, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: DbColors.card,
      indicatorColor: DbColors.crimson.withValues(alpha: 0.12),
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: DbColors.ink,
      contentTextStyle: TextStyle(color: Colors.white, fontSize: 16),
      behavior: SnackBarBehavior.floating,
    ),
    dividerTheme: const DividerThemeData(color: DbColors.line),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 16, color: DbColors.ink), // min 16px
      bodySmall: TextStyle(fontSize: 14, color: DbColors.slate),
    ),
  );
}
