import 'package:collection/collection.dart';

import 'stat.dart';

/// Profil de base d'un type de guerrier, tel que décrit dans un fichier de
/// bande.
///
/// Particularités prises en charge :
/// - le mouvement peut être un jet de dés (ex. Squig des cavernes : « 2D6 ») ;
///   il est alors conservé dans [movementDice] et `this[Stat.m]` vaut `null` ;
/// - un profil composite (ex. Char de la peste : char, roue, cheval, gardien)
///   range ses éléments dans [components], chacun avec des caractéristiques
///   partielles.
class Profile {
  const Profile({required this._values, this.movementDice, this.components = const {}});

  factory Profile.fromJson(Map<String, Object?> json) {
    final values = <Stat, int>{};
    String? dice;
    final components = <String, Map<Stat, int>>{};
    for (final entry in json.entries) {
      final stat = Stat.fromKey(entry.key);
      final value = entry.value;
      if (stat == Stat.m && value is String) {
        dice = value;
      } else if (stat != null && value is int) {
        values[stat] = value;
      } else if (stat == null && value is Map) {
        components[entry.key] = {for (final sub in value.entries) ?Stat.fromKey(sub.key as String): sub.value as int};
      } else {
        throw FormatException('Profil : valeur inattendue pour « ${entry.key} »');
      }
    }
    return Profile(values: values, movementDice: dice, components: components);
  }

  final Map<Stat, int> _values;

  /// Mouvement exprimé en dés (ex. « 2D6 »), sinon `null`.
  final String? movementDice;

  /// Éléments d'un profil composite, par nom (ex. `cart`, `horse`).
  final Map<String, Map<Stat, int>> components;

  /// Valeur d'une caractéristique, `null` si elle n'est pas un nombre fixe.
  int? operator [](Stat stat) => _values[stat];

  /// Texte affichable d'une caractéristique (« 2D6 » pour un mouvement en dés).
  String display(Stat stat) => stat == Stat.m && movementDice != null ? movementDice! : '${_values[stat] ?? '-'}';

  Map<String, Object?> toJson() => {
    for (final stat in Stat.values)
      if (stat == Stat.m && movementDice != null)
        stat.key: movementDice
      else if (_values[stat] != null)
        stat.key: _values[stat],
    for (final c in components.entries) c.key: {for (final v in c.value.entries) v.key.key: v.value},
  };

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      _eq.equals(other._values, _values) &&
      other.movementDice == movementDice &&
      other.components.length == components.length &&
      components.entries.every((e) => _eq.equals(other.components[e.key], e.value));

  static const _eq = MapEquality<Stat, int>();

  @override
  int get hashCode => Object.hash(
    Object.hashAll(Stat.values.map((s) => _values[s])),
    movementDice,
    Object.hashAllUnordered(components.keys),
  );

  @override
  String toString() => 'Profile(${Stat.values.map((s) => '${s.label}=${display(s)}').join(' ')})';
}

Profile profileFromJson(Map<String, Object?> json) => Profile.fromJson(json);
Map<String, Object?> profileToJson(Profile profile) => profile.toJson();
