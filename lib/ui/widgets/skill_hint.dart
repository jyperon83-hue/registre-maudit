// Compétence d'un guerrier avec un petit « ? » : un appui (ou le survol à la
// souris) affiche son effet (retours de test).

import 'package:flutter/material.dart';

import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/skills.dart';
import '../../domain/models/rules/warband_def.dart';

/// Compétence [skillId] de la liste [listId], `null` si inconnue.
Skill? findSkill(RulesCatalog catalog, WarbandDef def, String listId, String skillId) =>
    catalog.skillList(def, listId)?.skills.where((s) => s.id == skillId).firstOrNull;

class SkillHint extends StatelessWidget {
  const SkillHint({super.key, required this.name, required this.effect});

  final String name;
  final String effect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: effect,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 8),
      preferBelow: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        // Texte qui passe à la ligne, le « ? » à la fin.
        child: Text.rich(
          TextSpan(
            text: '$name ',
            style: theme.textTheme.bodyMedium,
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(
                  Icons.help_outline,
                  size: 16,
                  color: theme.colorScheme.primary,
                  semanticLabel: 'Effet de $name',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
