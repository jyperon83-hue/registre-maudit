// État d'une bande du joueur pendant sa création.
//
// Ces objets ne contiennent que des choix du joueur (types recrutés,
// équipement acheté, options). Tout ce qui se calcule à partir des règles
// (coûts, trésor, valeur de bande, validité) est calculé par le moteur
// (lib/domain/engine), jamais stocké, pour rester toujours cohérent.

import 'package:freezed_annotation/freezed_annotation.dart';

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
  }) = _WarbandState;

  const WarbandState._();

  factory WarbandState.fromJson(Map<String, Object?> json) => _$WarbandStateFromJson(json);

  /// Héros puis groupes d'hommes de main.
  List<WarriorState> get allWarriors => [...heroes, ...henchmen];

  WarriorState? warrior(String id) => allWarriors.where((w) => w.id == id).firstOrNull;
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

    /// Nombre de figurines : 1 pour un Héros, taille du groupe sinon.
    @Default(1) int size,

    /// Expérience (celle de chaque membre pour un groupe).
    @Default(0) int xp,

    /// Équipement de chaque figurine (identique dans un groupe).
    @Default([]) List<OwnedItem> equipment,

    /// Options payantes achetées (mutations, bénédictions), dans l'ordre
    /// d'achat : l'ordre détermine laquelle est au prix normal.
    @Default([]) List<String> options,
  }) = _WarriorState;

  factory WarriorState.fromJson(Map<String, Object?> json) => _$WarriorStateFromJson(json);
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
  }) = _OwnedItem;

  factory OwnedItem.fromJson(Map<String, Object?> json) => _$OwnedItemFromJson(json);
}
