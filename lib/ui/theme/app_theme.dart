// Thèmes de l'application (retours de test du 30/12/2026) : sombre noir et
// vert « malepierre » par défaut, clair au choix. Couleurs seulement : aucun
// logo, police ni illustration Games Workshop (CLAUDE.md).

import 'package:flutter/material.dart';

/// Vert malepierre : boutons, titres, éléments actifs.
const wyrdstoneGreen = Color(0xFF5FBF4A);

/// Rouge sombre : erreurs, morts.
const bloodRed = Color(0xFFE0574F);

/// Thème sombre : fond presque noir, surfaces vert-noir, texte gris clair.
ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: wyrdstoneGreen, brightness: Brightness.dark).copyWith(
    primary: wyrdstoneGreen,
    onPrimary: const Color(0xFF07140A),
    surface: const Color(0xFF0D100E),
    onSurface: const Color(0xFFE1E6E0),
    onSurfaceVariant: const Color(0xFFB4BDB2),
    surfaceContainerLowest: const Color(0xFF080A09),
    surfaceContainerLow: const Color(0xFF121713),
    surfaceContainer: const Color(0xFF161C17),
    surfaceContainerHigh: const Color(0xFF1C241D),
    surfaceContainerHighest: const Color(0xFF243026),
    error: bloodRed,
    onError: const Color(0xFF1A0504),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surfaceContainerLow,
      foregroundColor: scheme.onSurface,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(color: wyrdstoneGreen, fontWeight: FontWeight.w600),
    ),
    dividerColor: scheme.surfaceContainerHighest,
  );
}

/// Thème clair, dans les mêmes verts.
ThemeData lightTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: wyrdstoneGreen).copyWith(error: const Color(0xFFB3261E)),
);
