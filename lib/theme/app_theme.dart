import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const ink = Color(0xFF0E141C);
  static const panel = Color(0xFF151C27);
  static const line = Color(0xFF273142);
  static const text = Color(0xFFE8EDF5);
  static const muted = Color(0xFF93A0B4);
  static const buy = Color(0xFF3DDC84);
  static const sell = Color(0xFFFF5D73);
  static const accent = Color(0xFFE2B84A);

  static ThemeData dark() {
    const family = 'IBM Plex Sans';
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      fontFamily: family,
      colorScheme: const ColorScheme.dark(
        surface: panel,
        primary: accent,
        secondary: buy,
        error: sell,
        onSurface: text,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: text, fontFamily: family),
        bodyMedium: TextStyle(color: text, fontFamily: family),
        titleLarge: TextStyle(
          color: text,
          fontFamily: family,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: text,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: text,
          fontFamily: family,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: line),
        ),
      ),
      dividerColor: line,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ink,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: accent),
        ),
        labelStyle: const TextStyle(color: muted),
      ),
    );
  }
}
