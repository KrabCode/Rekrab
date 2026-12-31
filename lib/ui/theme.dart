import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../bots/reads.dart';
import '../l10n.dart';

const background = Color(0xFF0E1214);
const panel = Color(0xFF151B1E);
const raised = Color(0xFF20282C);
const felt = Color(0xFF1B1D1F);
const line = Color(0xFF2E393E);
const foam = Color(0xFFEBF0F0);
const mist = Color(0xFF93A2A7);
const ink = Color(0xFF0E1214);

/// For each Rekrab in the graph, and for warnings.
const crabRed = Color(0xFFF0573D);

/// Bahnschrift comes with Windows only.
const _font = kIsWeb ? 'Roboto' : 'Bahnschrift';

/// Bahnschrift has no ⅓.
const _fallback = ['Segoe UI'];

ThemeData buildTheme() => ThemeData(
      fontFamily: _font,
      fontFamilyFallback: _fallback,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: foam,
        onPrimary: ink,
        secondary: raised,
        onSecondary: foam,
        surface: background,
        onSurface: foam,
        error: crabRed,
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontSize: 64, fontWeight: FontWeight.w700),
        headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        bodyMedium: TextStyle(fontSize: 15, height: 1.4),
        bodySmall: TextStyle(fontSize: 13, color: mist),
      ),
      filledButtonTheme: FilledButtonThemeData(style: _button),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _button.copyWith(
          foregroundColor: const WidgetStatePropertyAll(foam),
          side: const WidgetStatePropertyAll(BorderSide(color: line)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? ink : mist),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? foam : raised),
        trackOutlineColor: const WidgetStatePropertyAll(line),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        activeTrackColor: foam,
        inactiveTrackColor: line,
        thumbColor: foam,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: raised),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: foam),
      ),
    );

final _button = ButtonStyle(
  shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
  textStyle: const WidgetStatePropertyAll(TextStyle(
      fontFamily: _font, fontFamilyFallback: _fallback, fontSize: 16, fontWeight: FontWeight.w600)),
);

Color gradeColor(Grade grade) => switch (grade) {
      Grade.good => const Color(0xFF86D8A8),
      Grade.close => const Color(0xFFEBD584),
      Grade.mistake => const Color(0xFFF5A35F),
      Grade.blunder => const Color(0xFFFF8571),
    };

String gradeName(Grade grade) => switch (grade) {
      Grade.good => t('Good'),
      Grade.close => t('Close'),
      Grade.mistake => t('Mistake'),
      Grade.blunder => t('Blunder'),
    };

String typeName(PlayerType type) => switch (type) {
      PlayerType.station => 'Station',
      PlayerType.nit => 'Nit',
      PlayerType.tag => 'TAG',
      PlayerType.lag => 'LAG',
      PlayerType.reg => 'Reg',
    };

/// Cool hues only, so types never look like grades or the crab.
Color typeColor(PlayerType type) => switch (type) {
      PlayerType.station => const Color(0xFF7AADFF),
      PlayerType.nit => const Color(0xFF62D4E3),
      PlayerType.tag => const Color(0xFFB79FFF),
      PlayerType.lag => const Color(0xFFF58AC8),
      PlayerType.reg => const Color(0xFFA9BED0),
    };

/// Like 10.4k or 20.2m from 10000 on, rounded towards zero.
String short(int n) {
  final size = n.abs();
  if (size < 10000) return '$n';
  final (unit, letter) = size < 1000000 ? (1000, 'k') : (1000000, 'm');
  final tenths = size * 10 ~/ unit;
  final digits = tenths < 1000 && tenths % 10 > 0
      ? '${tenths ~/ 10}.${tenths % 10}'
      : '${tenths ~/ 10}';
  return '${n < 0 ? '-' : ''}$digits$letter';
}

String signed(num value) {
  final n = value.round();
  return n > 0 ? '+${short(n)}' : short(n);
}

Color netColor(int net) => net > 0
    ? gradeColor(Grade.good)
    : net < 0
        ? gradeColor(Grade.blunder)
        : mist;
