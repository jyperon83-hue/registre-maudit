// Réglages de l'appareil (retours de test du 30/12/2026) : thème et dernière
// bande ouverte, relus tels qu'écrits ; valeurs par défaut si illisibles.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/ui/state/settings.dart';

void main() {
  test('aller-retour JSON', () {
    const s = AppSettings(themeMode: ThemeMode.light, lastWarbandId: 'b');
    final back = AppSettings.fromJson(s.toJson());
    expect(back.themeMode, ThemeMode.light);
    expect(back.lastWarbandId, 'b');
  });

  test('valeurs par défaut : thème sombre, aucune bande', () {
    final d = AppSettings.fromJson(const {'theme': 'inconnu'});
    expect(d.themeMode, ThemeMode.dark);
    expect(d.lastWarbandId, isNull);
  });
}
