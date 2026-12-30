// Réglages de l'appareil (retours de test du 30/12/2026) : thème clair ou
// sombre, dernière bande ouverte (raccourci « Reprendre » de l'accueil).
// Un petit fichier JSON dans le dossier de l'application, hors de la base :
// ce ne sont pas des données de jeu.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/ids.dart';

class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.dark, this.lastWarbandId, this.deviceId, this.playerName = ''});

  /// Sombre par défaut ; clair au choix.
  final ThemeMode themeMode;

  /// Dernière bande ouverte, pour « Reprendre ».
  final String? lastWarbandId;

  /// Lot D : identifiant de l'appareil dans les campagnes partagées (tiré une
  /// fois, au premier partage).
  final String? deviceId;

  /// Lot D : nom du joueur montré aux autres dans une campagne partagée.
  final String playerName;

  AppSettings copyWith({ThemeMode? themeMode, String? lastWarbandId, String? deviceId, String? playerName}) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        lastWarbandId: lastWarbandId ?? this.lastWarbandId,
        deviceId: deviceId ?? this.deviceId,
        playerName: playerName ?? this.playerName,
      );

  Map<String, Object?> toJson() => {
    'theme': themeMode.name,
    'lastWarband': lastWarbandId,
    if (deviceId != null) 'device': deviceId,
    if (playerName.isNotEmpty) 'player': playerName,
  };

  factory AppSettings.fromJson(Map<String, Object?> json) => AppSettings(
    themeMode: ThemeMode.values.where((m) => m.name == json['theme']).firstOrNull ?? ThemeMode.dark,
    lastWarbandId: json['lastWarband'] as String?,
    deviceId: json['device'] as String?,
    playerName: json['player'] as String? ?? '',
  );
}

/// Lecture et écriture des réglages.
abstract class SettingsStore {
  Future<AppSettings> read();
  Future<void> write(AppSettings settings);
}

/// Fichier `settings.json` du dossier de l'application. Une erreur de lecture
/// ou d'écriture n'empêche rien : on garde les réglages par défaut.
class FileSettingsStore implements SettingsStore {
  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/settings.json');

  @override
  Future<AppSettings> read() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return const AppSettings();
      return AppSettings.fromJson(jsonDecode(await file.readAsString()) as Map<String, Object?>);
    } on Object {
      return const AppSettings();
    }
  }

  @override
  Future<void> write(AppSettings settings) async {
    try {
      await (await _file()).writeAsString(jsonEncode(settings.toJson()));
    } on Object {
      // Réglage non gardé : sans conséquence sur les données de jeu.
    }
  }
}

/// Réglages en mémoire (tests).
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this.settings = const AppSettings()]);
  AppSettings settings;

  @override
  Future<AppSettings> read() async => settings;

  @override
  Future<void> write(AppSettings settings) async => this.settings = settings;
}

final settingsStoreProvider = Provider<SettingsStore>((ref) => FileSettingsStore());

final settingsProvider = AsyncNotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() => ref.read(settingsStoreProvider).read();

  Future<void> _save(AppSettings next) async {
    state = AsyncData(next);
    await ref.read(settingsStoreProvider).write(next);
  }

  Future<void> setThemeMode(ThemeMode mode) => _save((state.value ?? const AppSettings()).copyWith(themeMode: mode));

  Future<void> setLastWarband(String id) async {
    final current = state.value ?? const AppSettings();
    if (current.lastWarbandId != id) await _save(current.copyWith(lastWarbandId: id));
  }

  /// Lot D : identifiant de l'appareil, tiré et gardé au premier appel.
  Future<String> deviceId() async {
    final current = state.value ?? await future;
    if (current.deviceId case final id?) return id;
    final id = newId();
    await _save(current.copyWith(deviceId: id));
    return id;
  }

  Future<void> setPlayerName(String name) async =>
      _save((state.value ?? await future).copyWith(playerName: name.trim()));
}
