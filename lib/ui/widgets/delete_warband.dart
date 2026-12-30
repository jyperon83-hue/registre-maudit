import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../l10n/strings.dart';
import '../state/campaigns.dart';
import 'dialogs.dart';

/// Demande confirmation puis supprime la bande (retours de test : appui long
/// sur la liste, ou menu de la feuille de bande). Si elle est inscrite à une
/// campagne, la confirmation prévient que son historique y sera effacé.
/// [beforeDelete] s'exécute après la confirmation (ex. quitter la feuille).
/// Renvoie `true` si la bande est supprimée.
Future<bool> confirmDeleteWarband(
  BuildContext context,
  WidgetRef ref, {
  required String warbandId,
  required String name,
  String? campaignId,
  VoidCallback? beforeDelete,
}) async {
  final campaigns = ref.read(campaignListProvider).value ?? const [];
  final campaign = campaigns.where((c) => c.campaign.id == campaignId).firstOrNull?.campaign.name;
  final ok = await confirmAction(
    context,
    title: Strings.deleteWarband,
    message: Strings.deleteWarbandConfirm(name, campaign: campaign),
    confirmLabel: Strings.deleteWarband,
  );
  if (!ok) return false;
  beforeDelete?.call();
  await ref.read(warbandRepositoryProvider).delete(warbandId);
  return true;
}
