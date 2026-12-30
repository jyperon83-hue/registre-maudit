// Contrôles de cohérence entre fichiers de règles, après validation par schéma.
//
// Un schéma JSON ne vérifie qu'un fichier à la fois. Ici on vérifie que les
// références d'un fichier à l'autre existent (objets d'équipement, listes de
// compétences et de sorts, races) et quelques invariants que le schéma ne sait
// pas exprimer (plages des tables de progression, min ≤ max…).
// Les documents reçus sont supposés conformes à leur schéma.

import 'rules_loader.dart';

typedef JsonMap = Map<String, Object?>;

List<RulesError> checkRulesIntegrity({
  required JsonMap index,
  required JsonMap equipment,
  required JsonMap skills,
  required JsonMap spells,
  required JsonMap progression,
  required JsonMap injuries,
  required JsonMap exploration,
  required JsonMap trading,
  required JsonMap hiredSwords,
  required Map<String, JsonMap> warbands,
}) {
  final errors = <RulesError>[];
  final itemIds = _ids(equipment['items']! as List, RulesLoader.equipmentFile, 'items', errors);
  final skillListIds = (skills['lists']! as JsonMap).keys.toSet();
  final spellLists = (spells['lists']! as JsonMap).cast<String, JsonMap>();
  final races = {
    ...(progression['racialMaximums']! as JsonMap).keys,
    // Races sans maximums publiés (V2-5) : aucun avertissement de maximum.
    ...((progression['racesWithoutMaximums'] as JsonMap?) ?? const {}).keys,
  };

  _checkIndex(index, warbands, errors);
  _checkSkills(skills, errors);
  _checkSpells(spellLists, errors);
  _checkProgression(progression, errors);
  // Après-partie (V2-2).
  final warbandIds = {for (final e in (index['warbands']! as List).cast<JsonMap>()) e['id']! as String};
  final items = {
    for (final i in (equipment['items']! as List).cast<JsonMap>()) i['id']! as String: i['costBrace'] != null,
  };
  final catalog = {for (final i in (equipment['items']! as List).cast<JsonMap>()) i['id']! as String: i};
  _checkInjuries(injuries, _TableChecker(RulesLoader.injuriesFile, errors, items, warbandIds, catalog));
  _checkExploration(exploration, _TableChecker(RulesLoader.explorationFile, errors, items, warbandIds, catalog));
  _checkSuccession(progression, warbands, warbandIds, errors);
  // Objets réservés à certaines bandes (V2-5) : chaque bande doit exister.
  final catalogItems = (equipment['items']! as List).cast<JsonMap>();
  for (var i = 0; i < catalogItems.length; i++) {
    final reserved = (catalogItems[i]['warbands'] as List?)?.cast<String>() ?? const [];
    for (var j = 0; j < reserved.length; j++) {
      if (!warbandIds.contains(reserved[j])) {
        errors.add(
          RulesError(RulesLoader.equipmentFile, 'bande inconnue : « ${reserved[j]} »', path: 'items[$i].warbands[$j]'),
        );
      }
    }
  }
  // Glossaire des règles spéciales (retours de test) : ids uniques, et
  // chaque libellé commence au moins une règle d'objet.
  final glossary = ((equipment['specialRules'] as List?) ?? const []).cast<JsonMap>();
  _ids(glossary, RulesLoader.equipmentFile, 'specialRules', errors);
  final itemRules = [
    for (final i in catalogItems) ...((i['rules'] as List?) ?? const []).cast<String>().map((r) => r.toLowerCase()),
  ];
  for (var i = 0; i < glossary.length; i++) {
    final match = (glossary[i]['match']! as List).cast<String>();
    for (var j = 0; j < match.length; j++) {
      final m = match[j].toLowerCase();
      if (!itemRules.any((r) => r.startsWith(m))) {
        errors.add(
          RulesError(
            RulesLoader.equipmentFile,
            'aucune règle d\'objet ne commence par « ${match[j]} »',
            path: 'specialRules[$i].match[$j]',
          ),
        );
      }
    }
  }
  _checkHiredSwords(
    hiredSwords,
    warbands,
    errors,
    warbandIds: warbandIds,
    itemIds: itemIds,
    skillListIds: skillListIds,
    spellListIds: spellLists.keys.toSet(),
    races: races,
  );
  warbands.forEach((file, json) {
    _WarbandChecker(
      file,
      json,
      errors,
      itemIds: itemIds,
      skillListIds: skillListIds,
      spellListIds: spellLists.keys.toSet(),
      races: races,
    ).check();
  });
  return errors;
}

/// Francs-tireurs (lot B) : étiquettes des bandes connues, et chaque
/// référence (bandes, objets, listes, races, autres francs-tireurs) résolue.
void _checkHiredSwords(
  JsonMap doc,
  Map<String, JsonMap> warbands,
  List<RulesError> errors, {
  required Set<String> warbandIds,
  required Set<String> itemIds,
  required Set<String> skillListIds,
  required Set<String> spellListIds,
  required Set<String> races,
}) {
  const file = RulesLoader.hiredSwordsFile;
  final tags = (doc['tags']! as JsonMap).keys.toSet();
  warbands.forEach((warbandFile, json) {
    final own = ((json['tags'] as List?) ?? const []).cast<String>();
    for (var i = 0; i < own.length; i++) {
      if (!tags.contains(own[i])) {
        errors.add(
          RulesError(warbandFile, 'étiquette inconnue : « ${own[i]} » (hired_swords.json > tags)', path: 'tags[$i]'),
        );
      }
    }
  });
  final list = (doc['hiredSwords']! as List).cast<JsonMap>();
  final ids = _ids(list, file, 'hiredSwords', errors);
  void check(Object? values, Set<String> known, String what, String path) {
    final l = ((values as List?) ?? const []).cast<String>();
    for (var j = 0; j < l.length; j++) {
      if (!known.contains(l[j])) errors.add(RulesError(file, '$what inconnu(e) : « ${l[j]} »', path: '$path[$j]'));
    }
  }

  for (var i = 0; i < list.length; i++) {
    final h = list[i];
    final at = 'hiredSwords[$i]';
    final by = h['hiredBy']! as JsonMap;
    check(by['tags'], tags, 'étiquette', '$at.hiredBy.tags');
    check(by['exceptTags'], tags, 'étiquette', '$at.hiredBy.exceptTags');
    check(by['warbands'], warbandIds, 'bande', '$at.hiredBy.warbands');
    check(by['exceptWarbands'], warbandIds, 'bande', '$at.hiredBy.exceptWarbands');
    final variants = ((h['costVariants'] as List?) ?? const []).cast<JsonMap>();
    for (var j = 0; j < variants.length; j++) {
      final v = variants[j];
      check(v['ifTags'], tags, 'étiquette', '$at.costVariants[$j].ifTags');
      check(v['ifWarbands'], warbandIds, 'bande', '$at.costVariants[$j].ifWarbands');
      if (v['ifRace'] case final String race when !races.contains(race)) {
        errors.add(RulesError(file, 'race inconnue : « $race »', path: '$at.costVariants[$j].ifRace'));
      }
      if (v['hireCost'] == null && v['upkeep'] == null) {
        errors.add(RulesError(file, 'variante sans prix ni entretien', path: '$at.costVariants[$j]'));
      }
    }
    check(h['excludes'], ids, 'franc-tireur', '$at.excludes');
    check(h['equipment'], itemIds, 'objet', '$at.equipment');
    check(h['skillLists'], skillListIds, 'liste de compétences', '$at.skillLists');
    if (h['race'] case final String race when !races.contains(race)) {
      errors.add(RulesError(file, 'race inconnue : « $race »', path: '$at.race'));
    }
    if (h['spellList'] case final String spells when !spellListIds.contains(spells)) {
      errors.add(RulesError(file, 'liste de sorts inconnue : « $spells »', path: '$at.spellList'));
    }
    if (h['startingSpells'] != null && h['spellList'] == null) {
      errors.add(RulesError(file, 'sorts de départ sans liste de sorts', path: '$at.startingSpells'));
    }
    _ids((h['specialSkills'] as List?) ?? const [], file, '$at.specialSkills', errors);
  }
}

/// Ids d'une liste d'objets, en signalant les doublons.
Set<String> _ids(List<Object?> list, String file, String path, List<RulesError> errors) {
  final ids = <String>{};
  for (var i = 0; i < list.length; i++) {
    final id = (list[i]! as JsonMap)['id']! as String;
    if (!ids.add(id)) errors.add(RulesError(file, 'identifiant en double : « $id »', path: '$path[$i].id'));
  }
  return ids;
}

void _checkIndex(JsonMap index, Map<String, JsonMap> warbands, List<RulesError> errors) {
  const file = RulesLoader.indexFile;
  final entries = (index['warbands']! as List).cast<JsonMap>();
  _ids(entries, file, 'warbands', errors);
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    final json = warbands[entry['file']];
    if (json == null) continue; // Bande désactivée : fichier non chargé.
    for (final key in ['id', 'grade']) {
      if (json[key] != entry[key]) {
        errors.add(
          RulesError(
            file,
            '« $key » vaut ${_q(entry[key])} ici mais ${_q(json[key])} dans ${entry['file']}',
            path: 'warbands[$i].$key',
          ),
        );
      }
    }
  }
}

void _checkSkills(JsonMap skills, List<RulesError> errors) {
  (skills['lists']! as JsonMap).forEach((listId, list) {
    _ids((list! as JsonMap)['skills']! as List, RulesLoader.skillsFile, 'lists.$listId.skills', errors);
  });
}

void _checkSpells(Map<String, JsonMap> lists, List<RulesError> errors) {
  // Les sorts sont tirés sur une table D6 (Livre de règles, magie) : chaque
  // résultat de 1 à 6 doit apparaître exactement une fois.
  lists.forEach((listId, list) {
    final spells = (list['spells']! as List).cast<JsonMap>();
    _ids(spells, RulesLoader.spellsFile, 'lists.$listId.spells', errors);
    final rolls = spells.map((s) => s['d6']! as int).toList()..sort();
    if (rolls.join(',') != '1,2,3,4,5,6') {
      errors.add(
        RulesError(
          RulesLoader.spellsFile,
          'la table D6 doit couvrir 1 à 6 une seule fois (reçu : ${rolls.join(', ')})',
          path: 'lists.$listId.spells',
        ),
      );
    }
  });
}

void _checkProgression(JsonMap progression, List<RulesError> errors) {
  const file = RulesLoader.progressionFile;
  for (final key in ['heroThresholds', 'henchmenThresholds']) {
    final values = (progression[key]! as List).cast<int>();
    for (var i = 1; i < values.length; i++) {
      if (values[i] <= values[i - 1]) {
        errors.add(RulesError(file, 'les seuils doivent être strictement croissants', path: '$key[$i]'));
      }
    }
  }
  // Tables 2D6 : chaque résultat de 2 à 12 correspond à une seule ligne.
  for (final key in ['heroAdvanceTable', 'henchmanAdvanceTable']) {
    final rows = (progression[key]! as List).cast<JsonMap>();
    _checkRanges(rows, 2, 12, file, key, errors);
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final path = '$key[$i]';
      final needed = switch (row['result']) {
        'stat' => 'stat',
        'choice' => 'choices',
        'split' => 'split',
        _ => null,
      };
      if (needed != null && row[needed] == null) {
        errors.add(RulesError(file, 'le résultat « ${row['result']} » exige le champ « $needed »', path: path));
      }
      if (row['split'] case final List split) {
        _checkRanges(split.cast<JsonMap>(), 1, 6, file, '$path.split', errors);
      }
    }
  }
  final brackets = (progression['underdogBonus']! as List).cast<JsonMap>();
  for (var i = 0; i < brackets.length; i++) {
    final expectedMin = i == 0 ? 0 : (brackets[i - 1]['max'] as int? ?? -1) + 1;
    if (brackets[i]['min'] != expectedMin) {
      errors.add(
        RulesError(
          file,
          'les tranches doivent se suivre sans trou (min attendu : $expectedMin)',
          path: 'underdogBonus[$i].min',
        ),
      );
    }
    if (i < brackets.length - 1 && brackets[i]['max'] == null) {
      errors.add(
        RulesError(file, 'seule la dernière tranche peut être ouverte (max null)', path: 'underdogBonus[$i].max'),
      );
    }
  }
}

/// Vérifie que les plages [min, max] couvrent exactement [from, to].
void _checkRanges(List<JsonMap> rows, int from, int to, String file, String path, List<RulesError> errors) {
  final covered = <int, int>{};
  for (var i = 0; i < rows.length; i++) {
    final min = rows[i]['min']! as int;
    final max = rows[i]['max']! as int;
    if (min > max) errors.add(RulesError(file, 'min ($min) supérieur à max ($max)', path: '$path[$i]'));
    for (var v = min; v <= max; v++) {
      if (covered.containsKey(v)) {
        errors.add(RulesError(file, 'le résultat $v est couvert deux fois', path: '$path[$i]'));
      }
      covered[v] = i;
    }
  }
  final missing = [
    for (var v = from; v <= to; v++)
      if (!covered.containsKey(v)) v,
  ];
  if (missing.isNotEmpty) {
    errors.add(RulesError(file, 'résultat(s) non couvert(s) : ${missing.join(', ')}', path: path));
  }
}

class _WarbandChecker {
  _WarbandChecker(
    this.file,
    this.json,
    this.errors, {
    required this.itemIds,
    required this.skillListIds,
    required this.spellListIds,
    required this.races,
  });

  final String file;
  final JsonMap json;
  final List<RulesError> errors;
  final Set<String> itemIds;
  final Set<String> skillListIds;
  final Set<String> spellListIds;
  final Set<String> races;

  late final heroes = (json['heroes']! as List).cast<JsonMap>();
  late final henchmen = (json['henchmen']! as List).cast<JsonMap>();
  late final equipmentLists = (json['equipmentLists']! as JsonMap).cast<String, JsonMap>();
  late final options = ((json['purchasableOptions'] as JsonMap?) ?? const {}).keys.toSet();
  late final optionItemIds = {
    for (final list in ((json['purchasableOptions'] as JsonMap?) ?? const {}).values)
      for (final item in ((list as JsonMap)['items'] as List? ?? const []).cast<JsonMap>()) item['id'],
  };
  late final warriorIds = {...heroes, ...henchmen}.map((w) => w['id']! as String).toSet();
  late final bandSkillLists = {
    ...skillListIds,
    if (json['specialSkills'] case final JsonMap special) special['id']! as String,
    ...((json['extraSkillLists'] as JsonMap?) ?? const {}).keys,
  };
  late final bandSpellLists = (json['spellLists']! as List).cast<String>().toSet();

  void error(String path, String message) => errors.add(RulesError(file, message, path: path));

  void check() {
    final min = json['minWarriors']! as int;
    final max = json['maxWarriors']! as int;
    if (min > max) error('minWarriors', 'effectif minimum ($min) supérieur au maximum ($max)');

    // Livre de règles : une bande a exactement un chef.
    final leaders = heroes.where((h) => h['isLeader'] == true).toList();
    if (leaders.length != 1) {
      error('heroes', 'il faut exactement un type de Héros chef (isLeader), trouvé : ${leaders.length}');
    } else if (leaders.single['min'] != 1 || leaders.single['max'] != 1) {
      error('heroes', 'le chef « ${leaders.single['id']} » doit avoir min 1 et max 1');
    }

    _ids([...heroes, ...henchmen], file, 'heroes/henchmen', errors);

    for (final s in bandSpellLists) {
      if (!spellListIds.contains(s)) error('spellLists', 'liste de sorts inconnue : « $s »');
    }
    (json['maxWarriorsModifiers'] as List? ?? const []).cast<JsonMap>().asMap().forEach((i, m) {
      // Un guerrier de la bande, ou une option achetable (ex. Don d'Abhorash, Dragons de sang).
      if (!optionItemIds.contains(m['ifHas'])) _warriorRef('maxWarriorsModifiers[$i].ifHas', m['ifHas']);
    });

    for (var i = 0; i < heroes.length; i++) {
      _checkWarrior('heroes[$i]', heroes[i]);
      // Contraintes d'un type de Héros (V2-5, ex. Écuyers des Bretonniens).
      final constraints = (heroes[i]['constraints'] as List? ?? const []).cast<JsonMap>();
      for (var c = 0; c < constraints.length; c++) {
        _checkConstraint('heroes[$i].constraints[$c]', constraints[c]);
      }
    }
    for (var i = 0; i < henchmen.length; i++) {
      final h = henchmen[i];
      final path = 'henchmen[$i]';
      _checkWarrior(path, h);
      final gMin = h['groupMin']! as int;
      final gMax = h['groupMax'] as int?;
      if (gMax != null && gMin > gMax) error(path, 'groupMin ($gMin) supérieur à groupMax ($gMax)');
      if (h['ladsGotTalentSkillLists'] case final JsonMap lgt) {
        for (final key in ['only', 'exclude']) {
          for (final id in (lgt[key] as List? ?? const []).cast<String>()) {
            if (!skillListIds.contains(id)) {
              error('$path.ladsGotTalentSkillLists.$key', 'liste de compétences inconnue : « $id »');
            }
          }
        }
      }
      final constraints = (h['constraints'] as List? ?? const []).cast<JsonMap>();
      for (var c = 0; c < constraints.length; c++) {
        _checkConstraint('$path.constraints[$c]', constraints[c]);
      }
    }

    equipmentLists.forEach((listId, list) {
      final entries = (list['items']! as List).cast<JsonMap>();
      final seen = <String>{};
      for (var i = 0; i < entries.length; i++) {
        final e = entries[i];
        final path = 'equipmentLists.$listId.items[$i]';
        final item = e['item']! as String;
        if (!itemIds.contains(item)) error('$path.item', 'objet inconnu dans common/equipment.json : « $item »');
        if (!seen.add(item)) error('$path.item', 'objet en double dans la liste : « $item »');
        if (e['cost'] == null && e['costMultiplier'] == null) {
          error('$path.cost', 'prix absent : renseigner « cost » ou « costMultiplier »');
        }
        for (final w in (e['restrictedTo'] as List? ?? const []).cast<String>()) {
          _warriorRef('$path.restrictedTo', w);
        }
      }
    });
  }

  void _checkWarrior(String path, JsonMap w) {
    // Livre de règles : profil à 9 caractéristiques. Seul un profil composite
    // (éléments nommés, ex. Char de la peste) peut s'en passer.
    final profile = w['profile']! as JsonMap;
    final isComposite = profile.values.any((v) => v is Map);
    if (!isComposite) {
      for (final key in const ['M', 'WS', 'BS', 'S', 'T', 'W', 'I', 'A', 'Ld']) {
        if (!profile.containsKey(key)) error('$path.profile', 'caractéristique manquante : « $key »');
      }
    }
    final min = w['min']! as int;
    final max = w['max'] as int?;
    if (max != null && min > max) error(path, 'min ($min) supérieur à max ($max)');
    if (!races.contains(w['race'])) {
      error(
        '$path.race',
        'race inconnue dans common/progression.json (racialMaximums ou racesWithoutMaximums) : ${_q(w['race'])}',
      );
    }
    final eqList = w['equipmentList'] as String?;
    if (eqList != null && !equipmentLists.containsKey(eqList)) {
      error('$path.equipmentList', 'liste d\'équipement inconnue : « $eqList »');
    }
    for (final id in ((w['equipmentRestriction'] as JsonMap?)?['excludeItems'] as List? ?? const []).cast<String>()) {
      if (!itemIds.contains(id)) error('$path.equipmentRestriction.excludeItems', 'objet inconnu : « $id »');
    }
    for (final id in (w['skillLists'] as List? ?? const []).cast<String>()) {
      if (!bandSkillLists.contains(id)) error('$path.skillLists', 'liste de compétences inconnue : « $id »');
    }
    final spellList = w['spellList'] as String?;
    if (spellList != null && !bandSpellLists.contains(spellList)) {
      error('$path.spellList', 'liste de sorts « $spellList » absente de « spellLists » de la bande');
    }
    if (w['startingSpells'] != null && spellList == null) {
      error('$path.startingSpells', 'sorts de départ sans liste de sorts (« spellList »)');
    }
    if (w['options'] case final JsonMap o when !options.contains(o['list'])) {
      error('$path.options.list', 'options inconnues dans purchasableOptions : ${_q(o['list'])}');
    }
  }

  void _checkConstraint(String path, JsonMap c) {
    final type = c['type'];
    final units = (c['units'] as List?)?.cast<String>();
    if (units != null) {
      // Plusieurs types additionnés (V2-5, ex. Écuyers des Bretonniens).
      if (type != 'maxNotMoreThan' && type != 'maxPerUnits') {
        error('$path.units', '« units » ne vaut que pour « maxNotMoreThan » et « maxPerUnits »');
      }
      if (c['unit'] != null) error(path, '« unit » et « units » ne vont pas ensemble');
      for (var i = 0; i < units.length; i++) {
        _warriorRef('$path.units[$i]', units[i]);
      }
    } else if (type == 'requires' || type == 'maxNotMoreThan' || (type == 'maxPerUnits' && c['races'] == null)) {
      if (c['unit'] == null) {
        error(path, 'la contrainte « $type » exige le champ « unit »');
      } else {
        _warriorRef('$path.unit', c['unit']);
      }
    }
    if (type == 'maxPerUnits') {
      if (c['ratio'] == null) error(path, 'la contrainte « maxPerUnits » exige « ratio »');
      if (c['races'] != null && (c['unit'] != null || units != null)) {
        error(path, 'la contrainte « maxPerUnits » compte des races ou des guerriers, pas les deux');
      }
      for (final r in (c['races'] as List? ?? const []).cast<String>()) {
        if (!races.contains(r)) error('$path.races', 'race inconnue : « $r »');
      }
    }
  }

  void _warriorRef(String path, Object? id) {
    if (!warriorIds.contains(id)) error(path, 'guerrier inconnu dans cette bande : ${_q(id)}');
  }
}

String _q(Object? v) => v is String ? '« $v »' : '$v';

// -----------------------------------------------------------------------------
// Après-partie (V2-2) : tables de blessures graves et d'exploration
// -----------------------------------------------------------------------------

/// Valeurs possibles d'un jet : `D6` (1 à 6) ou `D66` (11 à 66, dizaines et
/// unités de 1 à 6).
List<int> _faces(String roll) => roll == 'D66'
    ? [
        for (var t = 1; t <= 6; t++)
          for (var u = 1; u <= 6; u++) t * 10 + u,
      ]
    : roll == 'D3'
    ? [1, 2, 3]
    : [1, 2, 3, 4, 5, 6];

/// Contrôles communs des tables : chaque valeur du dé apparaît une seule fois,
/// objets du catalogue, bandes connues.
class _TableChecker {
  _TableChecker(this.file, this.errors, this.items, this.warbandIds, this.catalog);

  /// Objets du catalogue, par id.
  final Map<String, JsonMap> catalog;

  final String file;
  final List<RulesError> errors;

  /// Objets du catalogue, et s'ils s'achètent par paire.
  final Map<String, bool> items;
  final Set<String> warbandIds;

  void error(String path, String message) => errors.add(RulesError(file, message, path: path));

  /// Les lignes [results] couvrent chaque valeur de [roll] exactement une fois.
  void coverage(String path, String roll, List<JsonMap> results) {
    final faces = _faces(roll);
    final seen = <int, int>{};
    for (var i = 0; i < results.length; i++) {
      final from = results[i]['from']! as int;
      final to = results[i]['to']! as int;
      if (from > to) error('$path[$i]', '« from » ($from) est supérieur à « to » ($to)');
      for (final f in faces.where((f) => f >= from && f <= to)) {
        seen[f] = (seen[f] ?? 0) + 1;
      }
      if (!faces.contains(from) || !faces.contains(to)) {
        error('$path[$i]', 'valeur impossible pour un $roll : $from-$to');
      }
    }
    final missing = faces.where((f) => seen[f] == null).toList();
    final twice = faces.where((f) => (seen[f] ?? 0) > 1).toList();
    if (missing.isNotEmpty) error(path, 'résultats du $roll sans ligne : ${missing.join(', ')}');
    if (twice.isNotEmpty) error(path, 'résultats du $roll sur plusieurs lignes : ${twice.join(', ')}');
  }

  void effects(String path, List<JsonMap> list) {
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      final at = '$path[$i]';
      String? need(List<String> keys) => keys.where((k) => e[k] == null).firstOrNull;
      final missing = switch (e['type']) {
        'stat' => need(['stat', 'value']),
        'missGames' => need(['games']),
        'multiple' || 'gold' || 'shards' || 'roll' => need(['roll']),
        'xp' => need(['value']),
        'item' => need(['name']),
        'explorationBonus' => need(['dice']),
        _ => null,
      };
      if (missing != null) error(at, 'champ « $missing » obligatoire pour un effet ${e['type']}');
      if (e['item'] case final String id) {
        if (!items.containsKey(id)) {
          error('$at.item', 'objet inconnu dans ${RulesLoader.equipmentFile} : « $id »');
        } else if (e['pair'] == true && items[id] != true) {
          error('$at.pair', '« $id » ne s\'achète pas par paire');
        }
      }
      // Objet au prix multiple (gromril) : une arme de base du catalogue, de
      // même catégorie et à prix fixe.
      if (e['baseItem'] case final String base) {
        final item = catalog[e['item']];
        final baseItem = catalog[base];
        if (item == null || item['costMultiplier'] == null) {
          error('$at.baseItem', 'seul un objet à « costMultiplier » a une arme de base');
        } else if (baseItem == null || baseItem['cost'] == null || baseItem['category'] != item['category']) {
          error('$at.baseItem', 'arme de base invalide : « $base »');
        }
      }
      if (e['type'] == 'roll') {
        final results = (e['results'] as List? ?? const []).cast<JsonMap>();
        if (results.isEmpty) error(at, 'jet sans résultats');
        coverage('$at.results', e['roll']! as String, results);
        table('$at.results', results);
      }
      if (e['type'] == 'choice') {
        final options = (e['options'] as List? ?? const []).cast<JsonMap>();
        if (options.length < 2) error(at, 'un choix demande au moins deux options');
        for (var j = 0; j < options.length; j++) {
          for (final key in ['onlyFor', 'notFor']) {
            for (final id in (options[j][key] as List? ?? const []).cast<String>()) {
              if (!warbandIds.contains(id)) error('$at.options[$j].$key', 'bande inconnue : « $id »');
            }
          }
          effects('$at.options[$j].effects', (options[j]['effects']! as List).cast<JsonMap>());
        }
      }
    }
  }

  void table(String path, List<JsonMap> results) {
    for (var i = 0; i < results.length; i++) {
      effects('$path[$i].effects', (results[i]['effects']! as List).cast<JsonMap>());
    }
  }
}

void _checkInjuries(JsonMap json, _TableChecker c) {
  final heroes = (json['heroes']! as List).cast<JsonMap>();
  c.coverage('heroes', 'D66', heroes);
  c.table('heroes', heroes);
  final ids = <String>{};
  for (var i = 0; i < heroes.length; i++) {
    final id = heroes[i]['id'] as String?;
    if (id == null) {
      c.error('heroes[$i]', 'identifiant « id » obligatoire pour une ligne de la table des Héros');
    } else if (!ids.add(id)) {
      c.error('heroes[$i].id', 'identifiant en double : « $id »');
    }
  }
  for (var i = 0; i < heroes.length; i++) {
    for (final (j, e) in (heroes[i]['effects']! as List).cast<JsonMap>().indexed) {
      for (final id in (e['reroll'] as List? ?? const []).cast<String>()) {
        if (!ids.contains(id)) c.error('heroes[$i].effects[$j].reroll', 'résultat inconnu : « $id »');
      }
    }
  }
}

void _checkExploration(JsonMap json, _TableChecker c) {
  // Table de la malepierre : tranches contiguës à partir de 1, la dernière
  // sans maximum.
  final shards = (json['shards']! as List).cast<JsonMap>();
  var next = 1;
  for (var i = 0; i < shards.length; i++) {
    final min = shards[i]['min']! as int;
    final max = shards[i]['max'] as int?;
    if (min != next) c.error('shards[$i].min', 'tranche attendue à partir de $next, reçu $min');
    if (max == null && i != shards.length - 1) c.error('shards[$i].max', 'seule la dernière tranche est sans maximum');
    if (max != null && max < min) c.error('shards[$i]', 'max ($max) inférieur à min ($min)');
    next = (max ?? min) + 1;
  }
  if (shards.isNotEmpty && shards.last['max'] != null) c.error('shards', 'la dernière tranche doit être sans maximum');

  // Lieux : un par multiple (2 à 6 dés identiques, de 1 à 6).
  final locations = (json['locations']! as List).cast<JsonMap>();
  _ids(locations, c.file, 'locations', c.errors);
  final combos = <String>{};
  for (var i = 0; i < locations.length; i++) {
    final dice = (locations[i]['dice']! as List).cast<int>();
    if (dice.toSet().length != 1) c.error('locations[$i].dice', 'un multiple est fait de dés identiques');
    if (!combos.add(dice.join())) c.error('locations[$i].dice', 'multiple en double : ${dice.join(' ')}');
    c.effects('locations[$i].effects', (locations[i]['effects']! as List).cast<JsonMap>());
  }
  final missing = [
    for (var n = 2; n <= 6; n++)
      for (var v = 1; v <= 6; v++)
        if (!combos.contains(List.filled(n, v).join())) List.filled(n, v).join(' '),
  ];
  if (missing.isNotEmpty) c.error('locations', 'multiples sans lieu : ${missing.join(', ')}');

  // Vente de la malepierre : tranches d'effectif contiguës, une valeur par
  // tranche, fragments de 1 à N.
  final sale = json['wyrdstoneSale']! as JsonMap;
  final brackets = (sale['warriorBrackets']! as List).cast<JsonMap>();
  next = 1;
  for (var i = 0; i < brackets.length; i++) {
    final min = brackets[i]['min']! as int;
    final max = brackets[i]['max'] as int?;
    if (min != next) c.error('wyrdstoneSale.warriorBrackets[$i].min', 'tranche attendue à partir de $next, reçu $min');
    if (max == null && i != brackets.length - 1) {
      c.error('wyrdstoneSale.warriorBrackets[$i].max', 'seule la dernière tranche est sans maximum');
    }
    next = (max ?? min) + 1;
  }
  final rows = (sale['rows']! as List).cast<JsonMap>();
  for (var i = 0; i < rows.length; i++) {
    if (rows[i]['shards'] != i + 1) c.error('wyrdstoneSale.rows[$i].shards', 'attendu ${i + 1}');
    if ((rows[i]['gold']! as List).length != brackets.length) {
      c.error('wyrdstoneSale.rows[$i].gold', '${brackets.length} valeurs attendues, une par tranche d\'effectif');
    }
    if (rows[i]['orMore'] == true && i != rows.length - 1) {
      c.error('wyrdstoneSale.rows[$i].orMore', 'seule la dernière ligne vaut « ou plus »');
    }
  }
}

void _checkSuccession(
  JsonMap progression,
  Map<String, JsonMap> warbands,
  Set<String> warbandIds,
  List<RulesError> errors,
) {
  const file = RulesLoader.progressionFile;
  final exceptions = ((progression['leaderSuccession']! as JsonMap)['exceptions']! as List).cast<JsonMap>();
  for (var i = 0; i < exceptions.length; i++) {
    final id = exceptions[i]['warband']! as String;
    if (!warbandIds.contains(id)) {
      errors.add(RulesError(file, 'bande inconnue : « $id »', path: 'leaderSuccession.exceptions[$i].warband'));
      continue;
    }
    final band = warbands.values.where((w) => w['id'] == id).firstOrNull;
    if (band == null) continue;
    final heroList = (band['heroes']! as List).cast<JsonMap>();
    final heroes = heroList.map((h) => h['id']).toSet();
    final ex = exceptions[i];
    void hero(Object? type, String path) {
      if (type != null && !heroes.contains(type)) {
        errors.add(
          RulesError(file, 'Héros inconnu dans « $id » : « $type »', path: 'leaderSuccession.exceptions[$i].$path'),
        );
      }
    }

    hero(ex['successor'], 'successor');
    final never = ((ex['neverLeader'] as List?) ?? const []).cast<String>();
    for (var j = 0; j < never.length; j++) {
      hero(never[j], 'neverLeader[$j]');
    }
    if (ex['newLeader'] case final JsonMap n) {
      final type = n['type'];
      hero(type, 'newLeader.type');
      // Le nouveau chef recruté est du type chef de la bande.
      final leader = heroList.where((h) => h['isLeader'] == true).firstOrNull?['id'];
      if (heroes.contains(type) && type != leader) {
        errors.add(
          RulesError(
            file,
            '« $type » n\'est pas le chef de « $id »',
            path: 'leaderSuccession.exceptions[$i].newLeader.type',
          ),
        );
      }
    }
    if (ex['collapsesWithoutSuccessor'] == true && ex['successor'] == null) {
      errors.add(
        RulesError(
          file,
          'collapsesWithoutSuccessor demande un successor',
          path: 'leaderSuccession.exceptions[$i].collapsesWithoutSuccessor',
        ),
      );
    }
    if (ex['noSuccessor'] == true && ex['newLeader'] == null) {
      errors.add(
        RulesError(file, 'noSuccessor demande un newLeader', path: 'leaderSuccession.exceptions[$i].noSuccessor'),
      );
    }
    if (ex['learnMagic'] == true && heroList.where((h) => h['isLeader'] == true).firstOrNull?['spellList'] == null) {
      errors.add(
        RulesError(
          file,
          'learnMagic : le chef de « $id » n\'a pas de liste de sorts',
          path: 'leaderSuccession.exceptions[$i].learnMagic',
        ),
      );
    }
  }
}
