import 'package:flutter/material.dart';

class AppColors {
  static const green = Color(0xFF1B5E20);
  static const greenSoft = Color(0xFFE3EDDF);
  static const offWhite = Color(0xFFFAF7F0);
  static const ink = Color(0xFF1F2A1F);
  static const riskLow = Color(0xFF2E7D32);
  static const riskModerate = Color(0xFF9A5B00);
  static const riskHigh = Color(0xFFB71C1C);
  static const neutral = Color(0xFF5F6368);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    primary: AppColors.green,
    surface: AppColors.offWhite,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.offWhite,
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink).copyWith(
          bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 17, color: AppColors.ink),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15.5, color: AppColors.ink),
        ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE6E1D6)),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.offWhite,
      foregroundColor: AppColors.green,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: AppColors.greenSoft),
  );
}
