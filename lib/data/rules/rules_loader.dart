// Chargement et validation des données de règles (assets/rules/).
//
// Étapes, pour chaque fichier :
//  1. lecture et décodage JSON (erreur de syntaxe → ligne et colonne) ;
//  2. validation contre son schéma (assets/rules/schema/*.schema.json) ;
//  3. contrôles de cohérence entre fichiers (rules_integrity.dart) ;
//  4. conversion en modèles typés (lib/domain/models/rules).
// Toutes les erreurs sont collectées avant d'échouer, pour qu'un auteur de
// données puisse tout corriger en une passe.

import 'dart:convert';

import '../../domain/models/rules/equipment.dart';
import '../../domain/models/rules/hired_sword.dart';
import '../../domain/models/rules/post_battle_rules.dart';
import '../../domain/models/rules/progression_rules.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/rules/skills.dart';
import '../../domain/models/rules/warband_def.dart';
import 'json_schema_validator.dart';
import 'rules_integrity.dart';

/// Accès en lecture aux fichiers de règles, par chemin relatif à
/// `assets/rules/` (ex. `common/equipment.json`).
///
/// L'application utilise le bundle d'assets Flutter ; les tests lisent le
/// disque ou une table en mémoire.
abstract interface class RulesSource {
  /// Renvoie le contenu du fichier, ou lève [RulesFileNotFound].
  Future<String> read(String path);
}

class RulesFileNotFound implements Exception {
  const RulesFileNotFound(this.path);
  final String path;
}

/// Une erreur lisible dans un fichier de règles.
class RulesError {
  const RulesError(this.file, this.message, {this.path = ''});

  /// Fichier concerné, relatif à `assets/rules/`.
  final String file;

  /// Emplacement dans le fichier (ex. `heroes[0].cost`), vide pour le fichier
  /// entier.
  final String path;
  final String message;

  @override
  String toString() => path.isEmpty ? '$file : $message' : '$file, $path : $message';
}

/// Les données de règles sont invalides : l'application ne peut pas démarrer.
class RulesLoadException implements Exception {
  RulesLoadException(this.errors);
  final List<RulesError> errors;

  @override
  String toString() =>
      'Données de règles invalides (${errors.length} erreur(s)) :\n${errors.map((e) => '- $e').join('\n')}';
}

class RulesLoader {
  RulesLoader(this.source);

  final RulesSource source;

  static const indexFile = 'index.json';
  static const equipmentFile = 'common/equipment.json';
  static const skillsFile = 'common/skills.json';
  static const spellsFile = 'common/spells.json';
  static const progressionFile = 'common/progression.json';
  static const injuriesFile = 'common/injuries.json';
  static const explorationFile = 'common/exploration.json';
  static const tradingFile = 'common/trading.json';
  static const hiredSwordsFile = 'common/hired_swords.json';

  /// Charge et valide toutes les données. Lève [RulesLoadException] si un
  /// fichier est absent, mal formé, non conforme à son schéma ou incohérent.
  Future<RulesCatalog> load() async {
    final errors = <RulesError>[];
    final schemas = await _loadSchemas();

    Future<Map<String, Object?>?> readValid(String file, String schema) async {
      final json = await _readJson(file, errors);
      if (json == null) return null;
      final violations = schemas[schema]!.validate(json);
      if (violations.isNotEmpty) {
        errors.addAll(violations.map((v) => RulesError(file, v.message, path: v.path)));
        return null;
      }
      return json as Map<String, Object?>;
    }

    final index = await readValid(indexFile, 'index');
    final equipment = await readValid(equipmentFile, 'equipment');
    final skills = await readValid(skillsFile, 'skills');
    final spells = await readValid(spellsFile, 'spells');
    final progression = await readValid(progressionFile, 'progression');
    final injuries = await readValid(injuriesFile, 'injuries');
    final exploration = await readValid(explorationFile, 'exploration');
    final trading = await readValid(tradingFile, 'trading');
    final hiredSwords = await readValid(hiredSwordsFile, 'hired_swords');

    // Bandes activées dans l'index (les autres restent dans le dépôt sans être
    // chargées, SPEC §7).
    final warbandJson = <String, Map<String, Object?>>{};
    if (index != null) {
      final entries = (index['warbands']! as List).cast<Map<String, Object?>>();
      for (final entry in entries.where((e) => e['enabled'] == true)) {
        final file = entry['file']! as String;
        final json = await readValid(file, 'warband');
        if (json != null) warbandJson[file] = json;
      }
    }

    if (errors.isNotEmpty) throw RulesLoadException(errors);

    // Les fichiers sont tous conformes à leur schéma : contrôles croisés.
    errors.addAll(
      checkRulesIntegrity(
        index: index!,
        equipment: equipment!,
        skills: skills!,
        spells: spells!,
        progression: progression!,
        injuries: injuries!,
        exploration: exploration!,
        trading: trading!,
        hiredSwords: hiredSwords!,
        warbands: warbandJson,
      ),
    );
    if (errors.isNotEmpty) throw RulesLoadException(errors);

    final hired = HiredSwordRules.fromJson(hiredSwords);
    return RulesCatalog(
      warbands: [for (final json in warbandJson.values) WarbandDef.fromJson(json)],
      equipment: {
        for (final item in (equipment['items']! as List).cast<Map<String, Object?>>())
          item['id']! as String: EquipmentItem.fromJson(item),
      },
      skillLists: {
        for (final e in (skills['lists']! as Map<String, Object?>).entries)
          e.key: SkillList.fromJson(e.value! as Map<String, Object?>),
      },
      spellLists: {
        for (final e in (spells['lists']! as Map<String, Object?>).entries)
          e.key: SpellList.fromJson(e.value! as Map<String, Object?>),
      },
      progression: ProgressionRules.fromJson(progression),
      injuries: InjuryRules.fromJson(injuries),
      exploration: ExplorationRules.fromJson(exploration),
      trading: TradingRules.fromJson(trading),
      itemRules: [
        for (final r in (equipment['specialRules'] as List? ?? const []).cast<Map<String, Object?>>())
          ItemRule.fromJson(r),
      ],
      hiredSwords: hired.hiredSwords,
      hiredSwordRules: hired.rules,
      warbandTags: hired.tags,
    );
  }

  Future<Map<String, JsonSchemaValidator>> _loadSchemas() async {
    const names = [
      'index',
      'equipment',
      'skills',
      'spells',
      'progression',
      'warband',
      'injuries',
      'exploration',
      'trading',
      'hired_swords',
    ];
    return {
      for (final name in names) name: JsonSchemaValidator.fromString(await source.read('schema/$name.schema.json')),
    };
  }

  Future<Object?> _readJson(String file, List<RulesError> errors) async {
    final String text;
    try {
      text = await source.read(file);
    } on RulesFileNotFound {
      errors.add(RulesError(file, 'fichier introuvable'));
      return null;
    }
    try {
      return jsonDecode(text);
    } on FormatException catch (e) {
      errors.add(RulesError(file, 'JSON invalide${_position(text, e.offset)} : ${e.message}'));
      return null;
    }
  }

  /// Position « ligne L, colonne C » d'une erreur de syntaxe.
  static String _position(String text, int? offset) {
    if (offset == null) return '';
    final before = text.substring(0, offset.clamp(0, text.length));
    final line = '\n'.allMatches(before).length + 1;
    final column = offset - (before.lastIndexOf('\n') + 1) + 1;
    return ' (ligne $line, colonne $column)';
  }
}
