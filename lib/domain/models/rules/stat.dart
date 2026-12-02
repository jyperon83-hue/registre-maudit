import 'package:json_annotation/json_annotation.dart';

/// Les 9 caractéristiques d'un profil Mordheim.
///
/// Livre de règles : profil M, CC, CT, F, E, PV, I, A, Cd.
/// Les clés JSON sont les abréviations anglaises (`M`, `WS`…), les libellés
/// affichés sont les abréviations françaises.
enum Stat {
  @JsonValue('M')
  m('M', 'M'),
  @JsonValue('WS')
  ws('WS', 'CC'),
  @JsonValue('BS')
  bs('BS', 'CT'),
  @JsonValue('S')
  s('S', 'F'),
  @JsonValue('T')
  t('T', 'E'),
  @JsonValue('W')
  w('W', 'PV'),
  @JsonValue('I')
  i('I', 'I'),
  @JsonValue('A')
  a('A', 'A'),
  @JsonValue('Ld')
  ld('Ld', 'Cd');

  const Stat(this.key, this.label);

  /// Clé utilisée dans les fichiers JSON.
  final String key;

  /// Abréviation française affichée.
  final String label;

  static Stat? fromKey(String key) {
    for (final stat in values) {
      if (stat.key == key) return stat;
    }
    return null;
  }
}
