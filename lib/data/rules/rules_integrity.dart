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
  required Map<String, JsonMap> warbands,
}) {
  final errors = <RulesError>[];
  final itemIds = _ids(equipment['items']! as List, RulesLoader.equipmentFile, 'items', errors);
  final skillListIds = (skills['lists']! as JsonMap).keys.toSet();
  final spellLists = (spells['lists']! as JsonMap).cast<String, JsonMap>();
  final races = (progression['racialMaximums']! as JsonMap).keys.toSet();

  _checkIndex(index, warbands, errors);
  _checkSkills(skills, errors);
  _checkSpells(spellLists, errors);
  _checkProgression(progression, errors);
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
      _warriorRef('maxWarriorsModifiers[$i].ifHas', m['ifHas']);
    });

    for (var i = 0; i < heroes.length; i++) {
      _checkWarrior('heroes[$i]', heroes[i]);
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
      error('$path.race', 'race inconnue dans common/progression.json (racialMaximums) : ${_q(w['race'])}');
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
    if ((type == 'requires' || type == 'maxNotMoreThan')) {
      if (c['unit'] == null) {
        error(path, 'la contrainte « $type » exige le champ « unit »');
      } else {
        _warriorRef('$path.unit', c['unit']);
      }
    }
    if (type == 'maxPerUnits') {
      if (c['ratio'] == null || c['races'] == null) {
        error(path, 'la contrainte « maxPerUnits » exige « ratio » et « races »');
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
