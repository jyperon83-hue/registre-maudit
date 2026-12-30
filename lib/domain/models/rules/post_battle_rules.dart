// Règles de l'après-partie (V2-2, SPEC §6.3) : blessures graves
// (common/injuries.json), exploration et vente de malepierre
// (common/exploration.json), commerce et recrutement entre les parties
// (common/trading.json). Les valeurs viennent des fichiers, qui citent leur
// source ; ce code n'en invente aucune. Le joueur lance toujours ses dés.

import 'package:freezed_annotation/freezed_annotation.dart';

import 'stat.dart';

part 'post_battle_rules.freezed.dart';
part 'post_battle_rules.g.dart';

/// Nature d'un effet de table.
enum EffectType {
  /// Le guerrier meurt : retiré de la bande, son équipement est perdu.
  dead,

  /// Relancer [TableEffect.roll] fois sur la même table (« Blessures
  /// multiples »), en relançant les résultats [TableEffect.reroll].
  multiple,

  /// Modification d'une caractéristique ([TableEffect.stat],
  /// [TableEffect.value]).
  stat,

  /// Parties manquées ([TableEffect.games], ex. `1` ou `D3`).
  missGames,

  /// Toutes les armes, armures et l'équipement sont perdus.
  loseEquipment,

  /// Capturé par la bande adverse.
  captured,

  /// XP gagnés ([TableEffect.value], nombre ou dés ; [TableEffect.who]).
  xp,

  /// Couronnes d'or pour le trésor ([TableEffect.roll], ex. `D6x10`).
  gold,

  /// Fragments de malepierre ([TableEffect.roll]).
  shards,

  /// Objet trouvé ([TableEffect.name], [TableEffect.item] s'il est au
  /// catalogue, [TableEffect.count], [TableEffect.minRoll]).
  item,

  /// Jet secondaire ([TableEffect.roll]) et ses [TableEffect.results].
  roll,

  /// Choix du joueur ou issue d'un test ([TableEffect.options]).
  choice,

  /// Effet seulement noté dans le journal (texte du résultat).
  note,

  /// Dés d'exploration en plus à la prochaine exploration.
  explorationBonus,
}

/// Effet d'un résultat de table.
@freezed
abstract class TableEffect with _$TableEffect {
  const factory TableEffect({
    required EffectType type,
    Stat? stat,

    /// Valeur : entier (modificateur, XP) ou expression de dés (`D3`).
    @JsonKey(fromJson: _valueFromJson) String? value,
    String? games,
    String? roll,
    @Default([]) List<String> reroll,

    /// `leader` ou `heroes` (XP répartis entre les Héros).
    String? who,
    String? name,
    String? item,

    /// Objet au prix multiple trouvé (arme en gromril) : son arme de base.
    String? baseItem,
    @Default(false) bool pair,
    String? count,

    /// Résultat minimal d'un D6 pour obtenir l'objet (`null` : automatique).
    int? minRoll,
    int? dice,
    @Default([]) List<TableResult> results,
    @Default([]) List<TableOption> options,
  }) = _TableEffect;

  factory TableEffect.fromJson(Map<String, Object?> json) => _$TableEffectFromJson(json);
}

String? _valueFromJson(Object? v) => v?.toString();

/// Ligne d'une table : jet de [from] à [to] (D6 ou D66).
@freezed
abstract class TableResult with _$TableResult {
  const factory TableResult({
    required int from,
    required int to,
    String? id,
    required String name,
    String? text,
    required List<TableEffect> effects,
  }) = _TableResult;

  factory TableResult.fromJson(Map<String, Object?> json) => _$TableResultFromJson(json);
}

/// Option d'un choix, éventuellement réservée à certaines bandes.
@freezed
abstract class TableOption with _$TableOption {
  const factory TableOption({
    required String name,
    String? text,
    required List<TableEffect> effects,
    List<String>? onlyFor,
    List<String>? notFor,
  }) = _TableOption;

  factory TableOption.fromJson(Map<String, Object?> json) => _$TableOptionFromJson(json);
}

/// Blessures graves (common/injuries.json).
@freezed
abstract class InjuryRules with _$InjuryRules {
  const factory InjuryRules({required HenchmanInjuryRule henchmen, required List<TableResult> heroes}) = _InjuryRules;

  factory InjuryRules.fromJson(Map<String, Object?> json) => _$InjuryRulesFromJson(json);
}

/// Homme de main hors de combat : mort sur un D6 de 1 à [deadMax].
@freezed
abstract class HenchmanInjuryRule with _$HenchmanInjuryRule {
  const factory HenchmanInjuryRule({required int deadMax, required String text}) = _HenchmanInjuryRule;

  factory HenchmanInjuryRule.fromJson(Map<String, Object?> json) => _$HenchmanInjuryRuleFromJson(json);
}

/// Exploration et vente de malepierre (common/exploration.json).
@freezed
abstract class ExplorationRules with _$ExplorationRules {
  const factory ExplorationRules({
    required ExplorationDice dice,
    required List<ShardBracket> shards,
    required String multiplesRule,
    required List<ExplorationLocation> locations,
    required WyrdstoneSale wyrdstoneSale,
  }) = _ExplorationRules;

  factory ExplorationRules.fromJson(Map<String, Object?> json) => _$ExplorationRulesFromJson(json);
}

@freezed
abstract class ExplorationDice with _$ExplorationDice {
  const factory ExplorationDice({
    required int perSurvivingHero,
    required int winnerBonus,
    required int max,
    required String text,
  }) = _ExplorationDice;

  factory ExplorationDice.fromJson(Map<String, Object?> json) => _$ExplorationDiceFromJson(json);
}

/// Total des dés d'exploration de [min] à [max] (`null` : sans limite).
@freezed
abstract class ShardBracket with _$ShardBracket {
  const factory ShardBracket({required int min, int? max, required int shards}) = _ShardBracket;

  factory ShardBracket.fromJson(Map<String, Object?> json) => _$ShardBracketFromJson(json);
}

/// Lieu trouvé avec un multiple ([dice], ex. `[3, 3, 3]`).
@freezed
abstract class ExplorationLocation with _$ExplorationLocation {
  const factory ExplorationLocation({
    required List<int> dice,
    required String id,
    required String name,
    required String text,
    required List<TableEffect> effects,
  }) = _ExplorationLocation;

  factory ExplorationLocation.fromJson(Map<String, Object?> json) => _$ExplorationLocationFromJson(json);
}

/// Table de vente de la malepierre : gain selon les fragments vendus et
/// l'effectif de la bande.
@freezed
abstract class WyrdstoneSale with _$WyrdstoneSale {
  const factory WyrdstoneSale({
    required bool oncePerPostBattle,
    required String text,
    required List<WarriorBracket> warriorBrackets,
    required List<WyrdstoneSaleRow> rows,
  }) = _WyrdstoneSale;

  factory WyrdstoneSale.fromJson(Map<String, Object?> json) => _$WyrdstoneSaleFromJson(json);
}

@freezed
abstract class WarriorBracket with _$WarriorBracket {
  const factory WarriorBracket({required int min, int? max}) = _WarriorBracket;

  factory WarriorBracket.fromJson(Map<String, Object?> json) => _$WarriorBracketFromJson(json);
}

/// [gold] : une valeur par tranche d'effectif ; [orMore] : vaut aussi pour
/// plus de fragments.
@freezed
abstract class WyrdstoneSaleRow with _$WyrdstoneSaleRow {
  const factory WyrdstoneSaleRow({required int shards, @Default(false) bool orMore, required List<int> gold}) =
      _WyrdstoneSaleRow;

  factory WyrdstoneSaleRow.fromJson(Map<String, Object?> json) => _$WyrdstoneSaleRowFromJson(json);
}

/// Commerce et recrutement entre les parties (common/trading.json).
@freezed
abstract class TradingRules with _$TradingRules {
  const factory TradingRules({
    required RareItemRules rareItems,
    required SellingRules selling,
    required NewHenchmenRules newHenchmen,
    required bool noSecondLeader,
    required bool deadEquipmentLost,
  }) = _TradingRules;

  factory TradingRules.fromJson(Map<String, Object?> json) => _$TradingRulesFromJson(json);
}

@freezed
abstract class RareItemRules with _$RareItemRules {
  const factory RareItemRules({
    required String text,
    required bool onePerHero,
    required bool outOfActionCannotSearch,
    required List<RarityModifier> modifiers,
    required String variablePriceText,
  }) = _RareItemRules;

  factory RareItemRules.fromJson(Map<String, Object?> json) => _$RareItemRulesFromJson(json);
}

@freezed
abstract class RarityModifier with _$RarityModifier {
  const factory RarityModifier({required String skill, required int value, required String text}) = _RarityModifier;

  factory RarityModifier.fromJson(Map<String, Object?> json) => _$RarityModifierFromJson(json);
}

/// Revente : [numerator]/[denominator] du prix.
@freezed
abstract class SellingRules with _$SellingRules {
  const factory SellingRules({required SellFraction fraction, required String text}) = _SellingRules;

  factory SellingRules.fromJson(Map<String, Object?> json) => _$SellingRulesFromJson(json);
}

@freezed
abstract class SellFraction with _$SellFraction {
  const factory SellFraction({required int numerator, required int denominator}) = _SellFraction;

  factory SellFraction.fromJson(Map<String, Object?> json) => _$SellFractionFromJson(json);
}

@freezed
abstract class NewHenchmenRules with _$NewHenchmenRules {
  const factory NewHenchmenRules({required int goldPerXp, required String text}) = _NewHenchmenRules;

  factory NewHenchmenRules.fromJson(Map<String, Object?> json) => _$NewHenchmenRulesFromJson(json);
}

/// Succession du chef (progression.json > leaderSuccession).
@freezed
abstract class LeaderSuccessionRules with _$LeaderSuccessionRules {
  const factory LeaderSuccessionRules({
    required String text,
    required bool keepsSkillLists,
    required bool usesLeaderEquipmentList,
    required List<SuccessionException> exceptions,
  }) = _LeaderSuccessionRules;

  factory LeaderSuccessionRules.fromJson(Map<String, Object?> json) => _$LeaderSuccessionRulesFromJson(json);
}

/// Exception propre à une bande.
/// - [successor] : type de Héros qui prend la tête en priorité, s'il est
///   imposé (ex. Nécromancien des Morts-vivants) ;
/// - [collapsesWithoutSuccessor] : sans Héros de ce type, la bande
///   s'effondre (aucun autre successeur) ;
/// - [noSuccessor] : aucun Héros ne prend la tête, la bande attend un
///   nouveau chef recruté ([newLeader]) ;
/// - [neverLeader] : types qui ne peuvent jamais devenir chef ;
/// - [learnMagic] : le nouveau chef peut apprendre la magie (liste de sorts
///   du chef d'origine) au lieu de sa première progression ;
/// - [newLeader] : type de chef qui peut être recruté après [NewLeaderRule.afterGames]
///   parties jouées depuis la mort du chef, et reprend alors la tête.
@freezed
abstract class SuccessionException with _$SuccessionException {
  const factory SuccessionException({
    required String warband,
    String? source,
    String? successor,
    @Default(false) bool collapsesWithoutSuccessor,
    @Default(false) bool noSuccessor,
    @Default([]) List<String> neverLeader,
    @Default(false) bool learnMagic,
    NewLeaderRule? newLeader,
    required String text,
  }) = _SuccessionException;

  factory SuccessionException.fromJson(Map<String, Object?> json) => _$SuccessionExceptionFromJson(json);
}

/// Nouveau chef recrutable après la mort du chef (ex. Vampire des
/// Morts-vivants, Prêtre skink des Hommes-lézards).
@freezed
abstract class NewLeaderRule with _$NewLeaderRule {
  const factory NewLeaderRule({required String type, required int afterGames}) = _NewLeaderRule;

  factory NewLeaderRule.fromJson(Map<String, Object?> json) => _$NewLeaderRuleFromJson(json);
}
