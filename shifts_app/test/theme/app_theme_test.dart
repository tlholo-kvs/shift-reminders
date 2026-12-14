import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifts_app/theme/app_theme.dart';

void main() {
  group('AppTheme.periodAt', () {
    test('separates morning, afternoon, and night', () {
      expect(
        AppTheme.periodAt(DateTime(2026, 1, 1, 5, 59)),
        AppDayPeriod.night,
      );
      expect(AppTheme.periodAt(DateTime(2026, 1, 1, 6)), AppDayPeriod.morning);
      expect(
        AppTheme.periodAt(DateTime(2026, 1, 1, 11, 59)),
        AppDayPeriod.morning,
      );
      expect(
        AppTheme.periodAt(DateTime(2026, 1, 1, 12)),
        AppDayPeriod.afternoon,
      );
      expect(
        AppTheme.periodAt(DateTime(2026, 1, 1, 17, 59)),
        AppDayPeriod.afternoon,
      );
      expect(AppTheme.periodAt(DateTime(2026, 1, 1, 18)), AppDayPeriod.night);
    });
  });

  test('night theme uses the twilight palette and Moonlight Cyan accents', () {
    expect(AppTheme.night.scaffoldBackgroundColor, Colors.transparent);
    expect(AppTheme.night.colorScheme.surface, const Color(0xFF1E293B));
    expect(AppTheme.night.colorScheme.primary, const Color(0xFF38BDF8));
    expect(AppTheme.night.colorScheme.tertiary, const Color(0xFF7DD3FC));
    expect(AppTheme.night.colorScheme.onSurface, const Color(0xFFF8FAFC));
    expect(
      AppTheme.night.colorScheme.onSurfaceVariant,
      const Color(0xFF94A3B8),
    );
  });

  test('morning and afternoon use their distinct reference palettes', () {
    expect(AppTheme.morning.scaffoldBackgroundColor, const Color(0xFFEAF6FF));
    expect(AppTheme.afternoon.scaffoldBackgroundColor, const Color(0xFFFFF8E8));
  });

  group('AppTheme.isDaytime', () {
    test('includes 06:00 and excludes 18:00', () {
      expect(AppTheme.isDaytime(DateTime(2026, 1, 1, 6)), isTrue);
      expect(AppTheme.isDaytime(DateTime(2026, 1, 1, 17, 59)), isTrue);
      expect(AppTheme.isDaytime(DateTime(2026, 1, 1, 18)), isFalse);
    });

    test('uses dark mode overnight', () {
      expect(AppTheme.isDaytime(DateTime(2026, 1, 1, 5, 59)), isFalse);
      expect(AppTheme.isDaytime(DateTime(2026, 1, 1, 23, 59)), isFalse);
    });
  });
}
