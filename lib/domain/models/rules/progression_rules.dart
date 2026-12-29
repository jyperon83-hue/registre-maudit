// Règles de progression (assets/rules/common/progression.json).
// Les valeurs viennent du fichier ; ce code n'en invente aucune.

import 'package:freezed_annotation/freezed_annotation.dart';

import 'post_battle_rules.dart';
import 'stat.dart';

part 'progression_rules.freezed.dart';
part 'progression_rules.g.dart';

@freezed
abstract class ProgressionRules with _$ProgressionRules {
  const factory ProgressionRules({
    /// Livre de règles : seuils de progression des Héros (à confirmer, SPEC §7).
    required List<int> heroThresholds,

    /// Livre de règles : seuils de progression des hommes de main.
    required List<int> henchmenThresholds,

    /// Livre de règles : +1 XP pour chaque survivant.
    required int survivalXp,
    required List<AdvanceRow> heroAdvanceTable,
    required List<AdvanceRow> henchmanAdvanceTable,
    required int henchmanMaxIncreasePerStat,
    required LadsGotTalentRules ladsGotTalent,

    /// Succession du chef (V2-2).
    required LeaderSuccessionRules leaderSuccession,
    required String statCapRule,
    required List<UnderdogBracket> underdogBonus,
    required WarbandRatingRules warbandRating,

    /// Libellés français des caractéristiques, par clé JSON.
    required Map<String, String> characteristics,
    @JsonKey(fromJson: _racialMaximumsFromJson, toJson: _racialMaximumsToJson)
    required Map<String, RacialMaximum> racialMaximums,

    /// Races sans maximums publiés (V2-5, ex. animaux) : id → libellé.
    @Default({}) Map<String, String> racesWithoutMaximums,
  }) = _ProgressionRules;

  factory ProgressionRules.fromJson(Map<String, Object?> json) => _$ProgressionRulesFromJson(json);
}

enum AdvanceResult {
  @JsonValue('new_skill')
  newSkill,
  @JsonValue('stat')
  stat,
  @JsonValue('choice')
  choice,
  @JsonValue('split')
  split,
  @JsonValue('lads_got_talent')
  ladsGotTalent,
}

/// Ligne d'une table de progression 2D6 (plage [min]-[max] incluse).
@freezed
abstract class AdvanceRow with _$AdvanceRow {
  const factory AdvanceRow({
    required int min,
    required int max,
    required AdvanceResult result,
    required String label,
    Stat? stat,
    List<Stat>? choices,

    /// Second jet D6 qui départage les caractéristiques.
    List<SplitRow>? split,
  }) = _AdvanceRow;

  factory AdvanceRow.fromJson(Map<String, Object?> json) => _$AdvanceRowFromJson(json);
}

@freezed
abstract class SplitRow with _$SplitRow {
  const factory SplitRow({required int min, required int max, required Stat stat}) = _SplitRow;

  factory SplitRow.fromJson(Map<String, Object?> json) => _$SplitRowFromJson(json);
}

@freezed
abstract class LadsGotTalentRules with _$LadsGotTalentRules {
  const factory LadsGotTalentRules({
    required int maxHeroes,
    required int skillListsToChoose,
    required bool immediateHeroAdvance,
    required bool rerollIfMaxHeroes,
  }) = _LadsGotTalentRules;

  factory LadsGotTalentRules.fromJson(Map<String, Object?> json) => _$LadsGotTalentRulesFromJson(json);
}

/// Livre de règles : bonus d'outsider selon l'écart de valeur de bande.
@freezed
abstract class UnderdogBracket with _$UnderdogBracket {
  const factory UnderdogBracket({required int min, int? max, required int xp}) = _UnderdogBracket;

  factory UnderdogBracket.fromJson(Map<String, Object?> json) => _$UnderdogBracketFromJson(json);
}

/// Livre de règles : valeur de bande = points par guerrier + total des XP.
@freezed
abstract class WarbandRatingRules with _$WarbandRatingRules {
  const factory WarbandRatingRules({
    required int pointsPerWarrior,
    required int pointsPerLargeCreature,
    required bool plusTotalXp,
  }) = _WarbandRatingRules;

  factory WarbandRatingRules.fromJson(Map<String, Object?> json) => _$WarbandRatingRulesFromJson(json);
}

/// Maximums raciaux d'une race (Livre de règles : tableau des maximums).
class RacialMaximum {
  const RacialMaximum({required this.name, required this.maximums});

  factory RacialMaximum.fromJson(Map<String, Object?> json) => RacialMaximum(
    name: json['name']! as String,
    maximums: {for (final stat in Stat.values) stat: json[stat.key]! as int},
  );

  final String name;
  final Map<Stat, int> maximums;

  int operator [](Stat stat) => maximums[stat]!;

  Map<String, Object?> toJson() => {'name': name, for (final e in maximums.entries) e.key.key: e.value};

  @override
  bool operator ==(Object other) =>
      other is RacialMaximum && other.name == name && Stat.values.every((s) => other.maximums[s] == maximums[s]);

  @override
  int get hashCode => Object.hash(name, Object.hashAll(Stat.values.map((s) => maximums[s])));
}

Map<String, RacialMaximum> _racialMaximumsFromJson(Map<String, Object?> json) => {
  for (final e in json.entries) e.key: RacialMaximum.fromJson(e.value! as Map<String, Object?>),
};

Map<String, Object?> _racialMaximumsToJson(Map<String, RacialMaximum> value) => {
  for (final e in value.entries) e.key: e.value.toJson(),
};
