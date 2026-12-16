import 'package:flutter/material.dart';

class TikeColors {
  static const navy = Color(0xFF0F172A);
  static const emerald = Color(0xFF10B981);
  static const darkEmerald = Color(0xFF047857);
  static const white = Color(0xFFFFFFFF);
  static const background = Color(0xFFF8FAFC);
  static const slate = Color(0xFF64748B);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFDC2626);
  static const border = Color(0xFFE2E8F0);
}

ThemeData buildTikeTheme() {
  final scheme = const ColorScheme.light(
    primary: TikeColors.emerald,
    onPrimary: TikeColors.white,
    primaryContainer: Color(0xFFD1FAE5),
    onPrimaryContainer: TikeColors.navy,
    secondary: TikeColors.navy,
    onSecondary: TikeColors.white,
    secondaryContainer: Color(0xFFE2E8F0),
    onSecondaryContainer: TikeColors.navy,
    surface: TikeColors.white,
    onSurface: TikeColors.navy,
    error: TikeColors.danger,
    onError: TikeColors.white,
    outline: TikeColors.border,
  );

  final baseText = Typography.material2021().black;
  final textTheme = baseText.copyWith(
    headlineLarge: baseText.headlineLarge?.copyWith(
      fontWeight: FontWeight.w800,
      color: TikeColors.navy,
    ),
    headlineMedium: baseText.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: TikeColors.navy,
    ),
    titleLarge: baseText.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: TikeColors.navy,
    ),
    titleMedium: baseText.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: TikeColors.navy,
    ),
    bodyLarge: baseText.bodyLarge?.copyWith(color: TikeColors.navy),
    bodyMedium: baseText.bodyMedium?.copyWith(color: TikeColors.navy),
    bodySmall: baseText.bodySmall?.copyWith(color: TikeColors.slate),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TikeColors.background,
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: TikeColors.background,
      foregroundColor: TikeColors.navy,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: TikeColors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: TikeColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TikeColors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TikeColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TikeColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TikeColors.emerald, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TikeColors.danger),
      ),
      labelStyle: const TextStyle(color: TikeColors.slate),
      prefixIconColor: TikeColors.slate,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: TikeColors.emerald,
        foregroundColor: TikeColors.white,
        disabledBackgroundColor: const Color(0xFFCBD5E1),
        disabledForegroundColor: TikeColors.white,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: TikeColors.navy,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: TikeColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: TikeColors.darkEmerald,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: TikeColors.navy,
      contentTextStyle: const TextStyle(color: TikeColors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: TikeColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: TikeColors.white,
      indicatorColor: const Color(0xFFD1FAE5),
      elevation: 8,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? TikeColors.darkEmerald : TikeColors.slate,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? TikeColors.darkEmerald : TikeColors.slate,
        );
      }),
    ),
    dividerTheme: const DividerThemeData(color: TikeColors.border, thickness: 1),
  );
}
