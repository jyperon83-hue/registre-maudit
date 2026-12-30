// Catalogue d'équipement (assets/rules/common/equipment.json) et listes
// d'équipement des bandes.

import 'package:freezed_annotation/freezed_annotation.dart';

part 'equipment.freezed.dart';
part 'equipment.g.dart';

enum EquipmentCategory {
  @JsonValue('corps_a_corps')
  melee('Corps à corps'),
  @JsonValue('tir')
  missile('Tir'),
  @JsonValue('poudre_noire')
  blackpowder('Poudre noire'),
  @JsonValue('armure')
  armour('Armure'),
  @JsonValue('divers')
  misc('Divers');

  const EquipmentCategory(this.label);
  final String label;
}

/// Rareté d'un objet : commun, Rare N, ou non renseignée dans les données.
class Rarity {
  const Rarity.common() : level = null, isCommon = true;
  const Rarity.rare(int this.level) : isCommon = false;
  const Rarity.unknown() : level = null, isCommon = false;

  /// Valeur N de « Rare N », `null` sinon.
  final int? level;
  final bool isCommon;

  bool get isUnknown => !isCommon && level == null;

  static Rarity fromJson(Object? json) => switch (json) {
    'commun' => const Rarity.common(),
    final int n => Rarity.rare(n),
    null => const Rarity.unknown(),
    _ => throw FormatException('Rareté inconnue : $json'),
  };

  static Object? toJson(Rarity rarity) => rarity.isCommon ? 'commun' : rarity.level;

  @override
  bool operator ==(Object other) => other is Rarity && other.level == level && other.isCommon == isCommon;

  @override
  int get hashCode => Object.hash(level, isCommon);

  @override
  String toString() => isCommon ? 'Commun' : (level == null ? 'Rareté inconnue' : 'Rare $level');
}

/// Objet du catalogue commun. Le prix de référence ([cost]) n'est pas celui
/// payé à la création : c'est celui de la liste d'équipement de la bande.
@freezed
abstract class EquipmentItem with _$EquipmentItem {
  const factory EquipmentItem({
    required String id,
    required String name,
    required EquipmentCategory category,
    int? cost,
    int? costBrace,

    /// Objet sans prix fixe : multiple du prix de l'arme de base au comptoir
    /// (ex. arme en gromril : 4).
    int? costMultiplier,
    @Default(false) bool firstFree,
    int? range,
    String? strength,
    String? save,
    @JsonKey(fromJson: Rarity.fromJson, toJson: Rarity.toJson) required Rarity rarity,

    /// Exceptions de rareté ou de prix selon la bande (texte de la source).
    String? rarityNote,
    required List<String> rules,

    /// Source d'un objet propre à une bande (V2-5).
    String? source,

    /// Bandes qui peuvent l'acheter au comptoir (vide : toutes). Ex. la
    /// Lame-étoile, « Amazons (Lustria) only » (V2-5).
    @Default([]) List<String> warbands,
  }) = _EquipmentItem;

  factory EquipmentItem.fromJson(Map<String, Object?> json) => _$EquipmentItemFromJson(json);
}

/// Liste d'équipement d'une bande (ex. « Équipement des Héros Eshin »).
@freezed
abstract class EquipmentList with _$EquipmentList {
  const factory EquipmentList({required String name, required List<EquipmentEntry> items}) = _EquipmentList;

  factory EquipmentList.fromJson(Map<String, Object?> json) => _$EquipmentListFromJson(json);
}

/// Ligne d'une liste d'équipement de bande, avec le prix payé à la création.
@freezed
abstract class EquipmentEntry with _$EquipmentEntry {
  const factory EquipmentEntry({
    /// Id d'un [EquipmentItem].
    required String item,

    /// `null` seulement si le prix est un multiple ([costMultiplier]).
    int? cost,

    /// Le premier exemplaire est gratuit (dague).
    @Default(false) bool firstFree,

    /// Prix de la paire (pistolets).
    int? costBrace,

    /// Prix = multiple du prix de l'arme choisie (armes en gromril).
    int? costMultiplier,

    /// Ids des guerriers autorisés à prendre l'objet (`null` = tous).
    List<String>? restrictedTo,
    String? note,
  }) = _EquipmentEntry;

  factory EquipmentEntry.fromJson(Map<String, Object?> json) => _$EquipmentEntryFromJson(json);
}

/// Règle spéciale nommée de l'équipement, avec sa description sourcée
/// (common/equipment.json > specialRules). Une règle d'objet qui commence
/// par un des libellés [match] reçoit cette description (retours de test).
@freezed
abstract class ItemRule with _$ItemRule {
  const factory ItemRule({
    required String id,
    required String name,
    required List<String> match,
    required String text,
    required String source,
  }) = _ItemRule;

  factory ItemRule.fromJson(Map<String, Object?> json) => _$ItemRuleFromJson(json);
}
