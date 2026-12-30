// Campagne partagée (lot D) : petites étapes communes aux écrans.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../state/settings.dart';
import 'dialogs.dart';

/// Demande le nom du joueur s'il n'est pas encore connu. Renvoie `false` si
/// le joueur renonce.
Future<bool> ensurePlayerName(BuildContext context, WidgetRef ref) async {
  final settings = await ref.read(settingsProvider.future);
  if (settings.playerName.isNotEmpty) return true;
  if (!context.mounted) return false;
  final name = await askText(context, title: Strings.playerName, label: Strings.playerName);
  if (name == null || name.trim().isEmpty) return false;
  await ref.read(settingsProvider.notifier).setPlayerName(name);
  return true;
}

/// Message court en bas de l'écran.
void showSnack(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));
