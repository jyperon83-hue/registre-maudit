import 'dart:convert';
import 'dart:io';

import 'package:mordheim_app/data/rules/rules_loader.dart';

/// Dossier des règles réelles, lu depuis le disque (tests lancés à la racine).
const rulesDir = 'assets/rules';

/// Source en mémoire : copie synchrone de tous les fichiers de règles réels,
/// que chaque test peut modifier ou supprimer.
class MemoryRulesSource implements RulesSource {
  MemoryRulesSource(this.files);

  /// Charge tous les fichiers .json de [rulesDir].
  factory MemoryRulesSource.real() {
    final root = Directory(rulesDir);
    return MemoryRulesSource({
      for (final f in root.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json')))
        f.path.substring(root.path.length + 1).replaceAll(r'\', '/'): f.readAsStringSync(),
    });
  }

  final Map<String, String> files;

  @override
  Future<String> read(String path) async => files[path] ?? (throw RulesFileNotFound(path));

  Map<String, Object?> json(String path) => jsonDecode(files[path]!) as Map<String, Object?>;

  /// Modifie un fichier JSON via [edit] puis le réécrit.
  void editJson(String path, void Function(Map<String, Object?> json) edit) {
    final value = json(path);
    edit(value);
    files[path] = const JsonEncoder.withIndent('  ').convert(value);
  }
}

/// Les 15 listes V1 : 13 bandes Core + 1a (variantes de Mercenaires comprises).
const v1Warbands = {
  'mercenaires_reikland',
  'mercenaires_middenheim',
  'mercenaires_marienburg',
  'culte_des_possedes',
  'soeurs_de_sigmar',
  'skaven_eshin',
  'morts_vivants',
  'chasseurs_de_sorcieres',
  'averlanders',
  'hommes_betes_pillards',
  'carnaval_du_chaos',
  'chasseurs_de_tresors_nains',
  'kislevites',
  'horde_orque',
  'ostlanders',
};

/// Bandes du grade 1b saisies au lot V2-5 (SPEC §3.2).
const grade1bWarbands = {
  'mootlanders',
  'amazones_lustrie',
  'amazones_mordheim',
  'pilleurs_de_tombes_arabes',
  'orques_noirs',
  'bretonniens',
  'elfes_noirs',
  'rangers_nains',
  'gobelins_des_forets',
  'ecole_artillerie_nuln',
  'bandits_hochland',
  'chasseurs_cornus',
  'eclaireurs_imperiaux',
  'hommes_lezards',
  'nordiques',
  'hors_la_loi_stirwood',
  'pirates',
  'gladiateurs',
  'guerriers_fantomes',
  'skaven_pestilens',
  'tileens_miragliens',
  'tileens_remasiens',
  'tileens_trantiens',
  'gardiens_des_tombes',
  'ostermarkers',
};

/// Bandes du grade 2b (lot C, PDF de Broheim), hors des Fimirs.
const grade2bWarbands = {
  'dragons_de_sang',
  'brigands_bretonniens',
  'chevaliers_errants',
  'corsaires_elfes_noirs',
  'disciples_de_maldred',
  'perdus',
  'necrarques',
  'skaven_pestilens_mousillon',
  'elfes_sylvains_arden',
  'forestiers_artois',
  'pirates_sartosiens',
  'pirates_estaliens',
  'pirates_wastelanders',
  'pirates_bretonniens',
  'contrebandiers_arabeens',
  'pirates_fantomes',
  'pillards_de_khorne',
  'patrouille_de_lothern',
  'orques_pirates',
  'orques_sauvages_sartosa',
  'pirates_mer_de_cathay',
  'tueurs_pirates',
  'night_haint',
  'strigany_des_rivieres',
  'garde_des_marais',
  'ingenieurs_exiles',
  'chevaliers_des_landes_ameres',
  'rois_de_la_pegre',
  'marchands_de_metal',
  'mootlanders_militants',
  'fantomes_des_mers',
  'pillards_de_stromfels',
  'alliance_des_bas_fonds',
  'guet_de_marienburg',
  'aventuriers_karak_azgal',
  'guildes_naines',
  'tueurs_nains_karak_azgal',
  'clan_mors',
  'clan_skryre',
  'gobelins_de_la_nuit_karak_azgal',
  'strigoi_karak_azgal',
  'orques_sauvages_karak_azgal',
  'couvee_de_ghurash',
  'horlogers',
  'garde_fierezza',
  'garde_halcon',
  'garde_baluardo',
  'confrerie_silencieuse',
  'clan_pristekk',
  'hauts_elfes',
  'clan_pestilens_lustrie',
  'clan_angrund',
  'croissant_tordu',
  'tribu_ghutani',
  'tribu_muzil',
  'tribu_turjuk',
  'clan_skryre_araby',
  'esclavagistes',
  'dechus',
};

/// Bandes hors des grades prévus, ajoutées à la demande (retours de test) :
/// Fimirs, puis tout le grade 2b (lot C).
const extraWarbands = {'fimirs', ...grade2bWarbands};

/// Lanceurs de sorts dont la source ne donne pas les sorts de départ (TODO
/// listés dans docs/REMARQUES.md).
const startingSpellsUnknown = {
  'priest_of_taal',
  'sorceress',
  'skink_priest',
  'shadow_weaver',
  'pestilens_sorcerer',
  'liche_priest',
  'prophet',
  'friar',
  'mist_mage',
  'mutant_priest',
  'strigoi_vampire',
  'tribu_muzil_scholar',
  'tribu_turjuk_scholar',
};
