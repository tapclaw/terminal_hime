import 'package:flutter/material.dart';
import 'app_tokens.dart';

class AppTheme {
  AppTheme._();

  static ThemeData light() => ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppTokens.background,
    colorScheme: const ColorScheme.light(
      primary: AppTokens.accent,
      surface: AppTokens.surface,
      error: AppTokens.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.background,
      foregroundColor: AppTokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      titleTextStyle: TextStyle(
        color: AppTokens.textPrimary,
        fontSize: AppTokens.headingM,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppTokens.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusM),
        side: const BorderSide(color: AppTokens.border, width: 0.5),
      ),
    ),
    dividerColor: AppTokens.border,
    useMaterial3: true,
  );

  static ThemeData dark() => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppTokens.backgroundDark,
    colorScheme: const ColorScheme.dark(
      primary: AppTokens.accent,
      surface: AppTokens.surfaceDark,
      error: AppTokens.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.backgroundDark,
      foregroundColor: AppTokens.textPrimaryDark,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      titleTextStyle: TextStyle(
        color: AppTokens.textPrimaryDark,
        fontSize: AppTokens.headingM,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppTokens.surfaceDark,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusM),
        side: const BorderSide(color: AppTokens.borderDark, width: 0.5),
      ),
    ),
    dividerColor: AppTokens.borderDark,
    useMaterial3: true,
  );
}
