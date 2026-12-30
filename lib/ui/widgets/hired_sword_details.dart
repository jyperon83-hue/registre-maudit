// Fiche d'un franc-tireur (common/hired_swords.json) : prix, profil,
// équipement fourni, compétences, sorts, règles spéciales, montures, bandes
// qui peuvent l'engager et source. Partagée par l'écran d'engagement et la
// fiche du guerrier (lot B).

import 'package:flutter/material.dart';

import '../../domain/models/rules/hired_sword.dart';
import '../../domain/models/rules/profile.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/stat.dart';
import '../../l10n/strings.dart';
import 'item_rules.dart';
import 'skill_hint.dart';

/// Profil sur une ligne, ex. « M 4  CC 3 … ».
String profileLine(Profile p) => Stat.values.map((s) => '${s.label} ${p.display(s)}').join('  ');

/// Prix d'engagement affiché : prix de la fiche, ou sa note (ex. « 2 trésors »).
String hireLabel(HiredSwordDef hs) => [if (hs.hireCost case final c?) Strings.co(c), ?hs.hireNote].join(' ; ');

class HiredSwordDetails extends StatelessWidget {
  const HiredSwordDetails({super.key, required this.catalog, required this.hs, this.showProfile = true});

  final RulesCatalog catalog;
  final HiredSwordDef hs;

  /// Le profil est déjà affiché (fiche du guerrier, avec ses progressions).
  final bool showProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Text(text, style: theme.textTheme.labelLarge),
    );
    Widget line(String text) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(text));
    final spells = hs.spellList == null ? null : catalog.spellLists[hs.spellList];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(Strings.hireLine(hireLabel(hs), Strings.upkeepLabel(hs.upkeep, hs.upkeepNote))),
        for (final v in hs.costVariants)
          line(
            '${v.text} : ${[if (v.hireCost case final c?) 'engagement ${Strings.co(c)}', if (v.upkeep case final u?) 'entretien ${Strings.co(u)}'].join(', ')}',
          ),
        if (showProfile) ...[label(Strings.profile), line(profileLine(hs.profile))],
        if (hs.companions.isNotEmpty) ...[
          label(Strings.companions),
          for (final c in hs.companions) line('${c.name} : ${profileLine(c.profile)}\n${c.note}'),
        ],
        label(Strings.providedEquipment),
        if (hs.equipment.isEmpty && hs.equipmentNote == null) line(Strings.noEquipment),
        if (hs.equipment.isNotEmpty)
          Wrap(
            spacing: 12,
            children: [
              for (final id in hs.equipment)
                ItemHint(catalog: catalog, label: catalog.equipment[id]?.name ?? id, item: catalog.equipment[id]),
            ],
          ),
        if (hs.equipmentNote case final note?) line(note),
        label(Strings.skillLists),
        line(
          [
            if (hs.skillLists.isNotEmpty) hs.skillLists.map((id) => catalog.skillLists[id]?.name ?? id).join(', '),
            ?hs.skillNote,
          ].join('\n'),
        ),
        if (hs.specialSkills.isNotEmpty)
          Wrap(
            spacing: 12,
            children: [for (final s in hs.specialSkills) SkillHint(name: s.name, effect: s.effect)],
          ),
        if (spells != null)
          line(
            '${Strings.spells} : ${spells.name}${hs.startingSpells == null ? '' : ' (${hs.startingSpells} au départ)'}',
          ),
        if (hs.specialRules.isNotEmpty) ...[
          label(Strings.specialRules),
          Wrap(
            spacing: 12,
            children: [for (final r in hs.specialRules) SkillHint(name: r.name, effect: r.effect)],
          ),
        ],
        label(Strings.hiredBy),
        line(hs.hiredBy.text),
        if (hs.notes case final notes?) ...[label(Strings.notes), line(notes)],
        if (hs.todo case final todo?) ...[
          label(Strings.missingData),
          Text(todo, style: TextStyle(color: theme.colorScheme.error)),
        ],
        label(Strings.source),
        Text('${Strings.grade(hs.grade.label)} · ${hs.source}', style: theme.textTheme.bodySmall),
      ],
    );
  }
}
