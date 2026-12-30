// État d'une bande du joueur.
//
// Ces objets ne contiennent que des choix et des saisies du joueur (types
// recrutés, équipement acheté, options, journal de progression). Tout ce qui
// se calcule à partir des règles (coûts, trésor, valeur de bande, validité,
// profil courant) est calculé par le moteur (lib/domain/engine), jamais
// stocké, pour rester toujours cohérent.

import 'package:freezed_annotation/freezed_annotation.dart';

import '../rules/stat.dart';
import 'advance.dart';

part 'warband_state.freezed.dart';
part 'warband_state.g.dart';

@freezed
abstract class WarbandState with _$WarbandState {
  const factory WarbandState({
    /// Id de la bande dans les règles (ex. `skaven_eshin`).
    required String typeId,
    required String name,

    /// Budget de départ, proposé selon la bande et modifiable à la création.
    required int startingGold,
    @Default([]) List<WarriorState> heroes,

    /// Groupes d'hommes de main.
    @Default([]) List<WarriorState> henchmen,

    /// Journal d'or (V2-3) : à partir du début de la campagne ([started]),
    /// chaque achat, vente, revenu ou ajustement y est une ligne.
    @Default([]) List<GoldEntry> gold,

    /// Réserve de la bande (V2-3) : équipement gardé pour plus tard
    /// (Livre de règles, « Selling » : « hoarded for future use »).
    @Default([]) List<StashedItem> stash,

    /// Héros désigné chef après la mort ou le départ du chef (V2-4,
    /// progression.json > leaderSuccession). `null` : le chef est le Héros du
    /// type chef.
    String? leaderId,

    /// Fragments de malepierre gardés, non vendus (V2-4).
    @Default(0) int wyrdstone,

    /// Francs-tireurs engagés (lot B, common/hired_swords.json). Ils ne
    /// comptent ni dans [allWarriors] ni dans les limites de la bande.
    @Default([]) List<WarriorState> hiredSwords,
  }) = _WarbandState;

  const WarbandState._();

  factory WarbandState.fromJson(Map<String, Object?> json) => _$WarbandStateFromJson(json);

  /// Héros puis groupes d'hommes de main.
  List<WarriorState> get allWarriors => [...heroes, ...henchmen];

  /// Guerrier, groupe ou franc-tireur d'id [id].
  WarriorState? warrior(String id) =>
      allWarriors.where((w) => w.id == id).firstOrNull ?? hiredSwords.where((w) => w.id == id).firstOrNull;

  /// Vrai si [id] est un franc-tireur.
  bool isHiredSword(String id) => hiredSwords.any((w) => w.id == id);

  /// Vrai si [id] progresse comme un Héros : un Héros, ou un franc-tireur
  /// (Livre de règles, « Hired Swords » : table de progression des Héros).
  bool advancesAsHero(String id) => isHero(id) || isHiredSword(id);

  /// Francs-tireurs encore dans la bande.
  List<WarriorState> get activeHiredSwords => hiredSwords.where((w) => !w.isRetired).toList();

  /// Vrai si [id] est un Héros, y compris un homme de main promu par « Le
  /// gars a du talent » (son type reste celui d'un homme de main).
  bool isHero(String id) => heroes.any((w) => w.id == id);

  /// Héros encore dans la bande (ni morts ni renvoyés, SPEC §2.5).
  List<WarriorState> get activeHeroes => heroes.where((w) => !w.isRetired).toList();

  /// Guerriers et groupes qui ont encore au moins une figurine active.
  List<WarriorState> get activeWarriors => allWarriors.where((w) => !w.isRetired).toList();

  /// Vrai une fois la campagne de la bande commencée (première partie) : le
  /// trésor se lit alors dans le journal d'or ([gold]), les achats s'y
  /// inscrivent et l'équipement retiré est vendu à moitié prix ou mis en
  /// réserve (SPEC §6.3, V2-3).
  bool get started => gold.any((e) => e.kind == GoldKind.start);

  /// XP totaux de la bande : l'expérience de chaque figurine active (celle du
  /// groupe pour chaque membre), comme dans la valeur de bande (F17).
  int get totalXp => allWarriors.fold(0, (sum, w) => sum + w.totalXp * w.activeSize);
}

/// Un Héros, ou un groupe d'hommes de main ([size] figurines au même
/// équipement).
@freezed
abstract class WarriorState with _$WarriorState {
  const factory WarriorState({
    /// Identifiant unique dans la bande, attribué par l'appelant.
    required String id,

    /// Id du type de guerrier dans les règles (ex. `black_skaven`).
    required String typeId,

    /// Nom donné par le joueur (peut être vide).
    @Default('') String name,

    /// Nombre de figurines achetées : 1 pour un Héros, taille du groupe sinon.
    /// Les figurines mortes ou renvoyées y restent (leur coût reste dépensé) ;
    /// celles encore dans la bande sont [activeSize].
    @Default(1) int size,

    /// Expérience à l'entrée dans la bande (XP de départ du type). L'XP
    /// gagnée ensuite est dans [advances] ; voir [totalXp].
    @Default(0) int startingXp,

    /// Équipement de chaque figurine (identique dans un groupe).
    @Default([]) List<OwnedItem> equipment,

    /// Options payantes achetées (mutations, bénédictions), dans l'ordre
    /// d'achat : l'ordre détermine laquelle est au prix normal.
    @Default([]) List<String> options,

    /// Journal de progression, du plus ancien au plus récent (F13).
    @Default([]) List<Advance> advances,

    /// Prix d'engagement payé, pour un franc-tireur (lot B).
    int? hirePrice,
  }) = _WarriorState;

  const WarriorState._();

  factory WarriorState.fromJson(Map<String, Object?> json) => _$WarriorStateFromJson(json);

  /// Expérience actuelle : XP de départ + XP saisis (celle de chaque membre
  /// pour un groupe).
  int get totalXp => advances.whereType<ExperienceGain>().fold(startingXp, (sum, a) => sum + a.xp);

  /// Caractéristiques perdues par blessure grave (V2-4), par caractéristique.
  Map<Stat, int> get injuryModifiers {
    final out = <Stat, int>{};
    for (final a in advances.whereType<Injury>()) {
      if (a.stat case final stat?) out[stat] = (out[stat] ?? 0) + a.value;
    }
    return out;
  }

  /// Total des gains saisis, par caractéristique.
  Map<Stat, int> get statGains {
    final out = <Stat, int>{};
    for (final a in advances.whereType<StatGain>()) {
      out[a.stat] = (out[a.stat] ?? 0) + a.value;
    }
    return out;
  }

  /// Compétences obtenues, dans l'ordre.
  List<SkillGain> get skills => advances.whereType<SkillGain>().toList();

  /// Sorts obtenus, dans l'ordre.
  List<SpellGain> get spells => advances.whereType<SpellGain>().toList();

  /// Promotion par « Le gars a du talent », s'il y en a eu une.
  Promotion? get promotion => advances.whereType<Promotion>().firstOrNull;

  /// Figurines retirées de la bande (mortes ou renvoyées, SPEC §2.5).
  int get retiredCount => advances.whereType<Retirement>().fold(0, (sum, a) => sum + a.count);

  /// Figurines encore dans la bande : elles seules comptent dans l'effectif,
  /// les limites et la valeur de bande.
  int get activeSize => size - retiredCount;

  /// Vrai si le Héros, ou tout le groupe, a quitté la bande (F07 : statut
  /// « retiré »). Un groupe vide sans retrait (saisie invalide) n'est pas
  /// retiré : la validation le signale.
  bool get isRetired => retiredCount > 0 && activeSize <= 0;
}

/// Un objet acheté.
@freezed
abstract class OwnedItem with _$OwnedItem {
  const factory OwnedItem({
    /// Id de l'objet dans le catalogue d'équipement.
    required String item,

    /// Achat de la paire (ex. paire de pistolets, au prix `costBrace`).
    @Default(false) bool pair,

    /// Pour un objet dont le prix est un multiple (arme en gromril) : l'arme de
    /// base dont il est la version améliorée.
    String? baseItem,

    /// Objet libre ([customId]) : nom saisi par le joueur (artefact, objet de
    /// quête) ou nom d'une trouvaille hors catalogue (exploration).
    String? name,

    /// Objet libre : description saisie, ou texte de la trouvaille.
    String? note,
  }) = _OwnedItem;

  const OwnedItem._();

  /// Id des objets libres : hors catalogue, gratuits, sans jet de rareté ni
  /// liste d'équipement (retours de test du 30/12/2026).
  static const customId = 'objet_libre';

  /// Vrai pour un objet libre (artefact, objet de quête, trouvaille).
  bool get isCustom => item == customId;

  factory OwnedItem.fromJson(Map<String, Object?> json) => _$OwnedItemFromJson(json);
}

/// Nature d'une ligne du journal d'or.
enum GoldKind {
  /// Trésor restant au début de la campagne (budget de départ − dépenses).
  start('Début de campagne'),

  /// Revenus d'après-partie (vente de malepierre, trouvailles).
  income('Revenus'),

  /// Revente d'équipement.
  sale('Vente'),

  /// Achat d'équipement ou d'option.
  purchase('Achat'),

  /// Recrutement de Héros ou d'hommes de main, engagement d'un franc-tireur.
  recruitment('Recrutement'),

  /// Entretien d'un franc-tireur après la partie (lot B) ; [GoldEntry.warriorId]
  /// dit lequel.
  upkeep('Entretien'),

  /// Correction saisie par le joueur.
  adjustment('Ajustement'),

  /// Exploration enregistrée pour une partie (montant 0) : une seule par
  /// partie (retours de test du 30/12/2026).
  exploration('Exploration');

  const GoldKind(this.label);
  final String label;
}

/// Ligne du journal d'or : [amount] couronnes (positif : gain, négatif :
/// dépense).
@freezed
abstract class GoldEntry with _$GoldEntry {
  const factory GoldEntry({
    required DateTime date,

    /// Partie de campagne en cours lors de la saisie, s'il y en a une.
    String? gameId,
    required GoldKind kind,
    required int amount,

    /// Description (ex. « Épée — Hans »).
    @Default('') String label,

    /// Guerrier concerné, pour l'entretien d'un franc-tireur (lot B).
    String? warriorId,
  }) = _GoldEntry;

  factory GoldEntry.fromJson(Map<String, Object?> json) => _$GoldEntryFromJson(json);
}

/// Objet de la réserve, avec son prix de base ([baseCost]) : la revente en
/// rapporte la moitié (Livre de règles : « half of the basic cost only »).
@freezed
abstract class StashedItem with _$StashedItem {
  const factory StashedItem({required OwnedItem item, required int baseCost}) = _StashedItem;

  factory StashedItem.fromJson(Map<String, Object?> json) => _$StashedItemFromJson(json);
}
