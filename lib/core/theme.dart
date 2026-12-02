import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AppColors {
  static const background = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFFFF8A19);
  static const primarySoft = Color(0xFFFFF2E2);
  static const inkWarm = Color(0xFF7A2D11);
  static const textSecondary = Color(0xFFB45D36);
  static const inkNeutral = Color(0xFF242124);
  static const borderSoft = Color(0xFFEFE5DF);
}

ThemeData wardrobeTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
    primary: AppColors.inkWarm,
    onPrimary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.inkNeutral,
    outlineVariant: AppColors.borderSoft,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.inkWarm,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.inkWarm,
      ),
    ),
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.inkWarm,
      ),
      titleMedium: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppColors.inkWarm,
      ),
      bodyMedium: TextStyle(fontSize: 14, color: AppColors.inkNeutral),
      bodySmall: TextStyle(fontSize: 12, color: AppColors.textSecondary),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.inkNeutral,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    dividerColor: AppColors.borderSoft,
  );
}
