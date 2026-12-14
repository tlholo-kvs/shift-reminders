import 'package:flutter/material.dart';

enum AppDayPeriod { morning, afternoon, night }

class AppTheme {
  static AppDayPeriod periodAt(DateTime time) {
    if (time.hour >= 6 && time.hour < 12) return AppDayPeriod.morning;
    if (time.hour >= 12 && time.hour < 18) return AppDayPeriod.afternoon;
    return AppDayPeriod.night;
  }

  static bool isDaytime(DateTime time) => periodAt(time) != AppDayPeriod.night;

  static ThemeData forPeriod(AppDayPeriod period) {
    return switch (period) {
      AppDayPeriod.morning => morning,
      AppDayPeriod.afternoon => afternoon,
      AppDayPeriod.night => night,
    };
  }

  static ThemeData get light => morning;

  static ThemeData get morning => _create(
    brightness: Brightness.light,
    canvas: const Color(0xFFEAF6FF),
    surface: const Color(0xFFF7FBFF),
    surfaceContainer: const Color(0xFFE5F2FC),
    surfaceContainerHighest: const Color(0xFFD6EAF8),
    primary: const Color(0xFFF26A4F),
    tertiary: const Color(0xFFF26A4F),
    onSurface: const Color(0xFF1D2B3A),
    onSurfaceVariant: const Color(0xFF586A7D),
    outline: const Color(0xFFCADCEB),
  );

  static ThemeData get afternoon => _create(
    brightness: Brightness.light,
    canvas: const Color(0xFFFFF8E8),
    surface: const Color(0xFFFFFEF8),
    surfaceContainer: const Color(0xFFFFEFC8),
    surfaceContainerHighest: const Color(0xFFFFE0A1),
    primary: const Color(0xFFE97835),
    tertiary: const Color(0xFFE97835),
    onSurface: const Color(0xFF382617),
    onSurfaceVariant: const Color(0xFF71553A),
    outline: const Color(0xFFEBD5AE),
  );

  static ThemeData get dark => night;

  static ThemeData get night => _create(
    brightness: Brightness.dark,
    canvas: const Color(0xFF0F172A),
    surface: const Color(0xFF1E293B),
    surfaceContainer: const Color(0xFF1E293B),
    surfaceContainerHighest: const Color(0xFF334155),
    primary: const Color(0xFF38BDF8),
    tertiary: const Color(0xFF7DD3FC),
    onSurface: const Color(0xFFF8FAFC),
    onSurfaceVariant: const Color(0xFF94A3B8),
    outline: const Color(0xFF475569),
  );

  static ThemeData _create({
    required Brightness brightness,
    required Color canvas,
    required Color surface,
    required Color surfaceContainer,
    required Color surfaceContainerHighest,
    required Color primary,
    required Color tertiary,
    required Color onSurface,
    required Color onSurfaceVariant,
    required Color outline,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: Colors.white,
      secondary: primary,
      onSecondary: Colors.white,
      tertiary: tertiary,
      onTertiary: onSurface,
      error: const Color(0xFFB3261E),
      onError: Colors.white,
      surface: surface,
      onSurface: onSurface,
      surfaceContainer: surfaceContainer,
      surfaceContainerHighest: surfaceContainerHighest,
      onSurfaceVariant: onSurfaceVariant,
      outline: outline,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: brightness == Brightness.dark
          ? Colors.transparent
          : canvas,
      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.dark
            ? Colors.transparent
            : canvas,
        foregroundColor: onSurface,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: onSurface,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        titleLarge: TextStyle(color: onSurface, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
        bodyMedium: TextStyle(color: onSurface, fontWeight: FontWeight.w500),
      ),
      dividerColor: outline,
      iconTheme: IconThemeData(color: onSurface),
      listTileTheme: ListTileThemeData(
        textColor: onSurface,
        iconColor: onSurfaceVariant,
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: TextStyle(color: onSurfaceVariant),
        hintStyle: TextStyle(color: onSurfaceVariant),
        border: OutlineInputBorder(borderSide: BorderSide(color: outline)),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              brightness == Brightness.dark &&
                  states.contains(WidgetState.selected)
              ? primary
              : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              brightness == Brightness.dark &&
                  states.contains(WidgetState.selected)
              ? primary.withValues(alpha: 0.45)
              : surfaceContainerHighest,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    );
  }
}
