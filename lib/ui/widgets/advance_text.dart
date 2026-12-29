import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/warband_def.dart';
import '../../domain/models/warband/advance.dart';
import '../../l10n/strings.dart';

/// Libellé d'une entrée du journal de progression (F13), ex. « +1 A »,
/// « Compétence : Résistant (Force) ».
String describeAdvance(RulesCatalog catalog, WarbandDef def, WarriorDef type, Advance advance) {
  String listName(String id) => catalog.skillList(def, id)?.name ?? id;
  return switch (advance) {
    ExperienceGain(:final xp) => '+${Strings.xp(xp)}',
    StatGain(:final stat, :final value) => '+$value ${stat.label}',
    SkillGain(:final skillId, :final listId) =>
      '${Strings.addSkill} : ${skillName(catalog, def, listId, skillId)} (${listName(listId)})',
    SpellGain(:final spellId, :final starting) =>
      '${starting ? Strings.startingSpell : Strings.addSpell} : ${spellName(catalog, type, spellId)}',
    Promotion(:final skillLists) => '${Strings.ladsGotTalent} : devient Héros (${skillLists.map(listName).join(', ')})',
    Retirement(:final count, :final reason) =>
      '${Strings.retired} : ${reason.label.toLowerCase()}${count > 1 ? ' ($count figurines)' : ''}',
    Injury(:final name, :final stat, :final value, :final text) => [
      '${Strings.injury} : $name',
      if (stat != null) '${value > 0 ? '+' : ''}$value ${stat.label}',
      if (text.isNotEmpty) text,
    ].join(' — '),
  };
}

String skillName(RulesCatalog catalog, WarbandDef def, String listId, String skillId) =>
    catalog.skillList(def, listId)?.skills.where((s) => s.id == skillId).firstOrNull?.name ?? skillId;

String spellName(RulesCatalog catalog, WarriorDef type, String spellId) =>
    catalog.spellLists[type.spellList]?.spells.where((s) => s.id == spellId).firstOrNull?.name ?? spellId;
