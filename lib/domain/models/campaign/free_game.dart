// Parties libres (V2-1, SPEC §6.3) : une partie jouée hors campagne est
// seulement notée. Elle ne modifie pas la bande (ni XP, ni instantané).

import 'package:freezed_annotation/freezed_annotation.dart';

part 'free_game.freezed.dart';
part 'free_game.g.dart';

/// Résultat d'une partie libre, du point de vue de la bande.
enum FreeGameResult {
  win('Victoire'),
  loss('Défaite'),
  draw('Match nul');

  const FreeGameResult(this.label);
  final String label;
}

@freezed
abstract class FreeGame with _$FreeGame {
  const factory FreeGame({
    required String id,
    required String warbandId,
    required DateTime date,

    /// Adversaire, en texte libre (nom du joueur ou de sa bande).
    @Default('') String opponent,

    /// Résultat, facultatif.
    FreeGameResult? result,
    @Default('') String notes,
  }) = _FreeGame;

  factory FreeGame.fromJson(Map<String, Object?> json) => _$FreeGameFromJson(json);
}
