// Fichier de sauvegarde (F19) : export et import JSON d'une bande ou d'une
// campagne complète (bandes, parties, instantanés).
//
// Dart pur : aucune dépendance à Flutter ni à la base, pour être testé seul.
// Le format est documenté dans docs/SAUVEGARDE.md.

import 'dart:convert';

import '../../domain/models/campaign/campaign.dart';
import '../../domain/models/campaign/free_game.dart';
import '../../domain/models/rules/rules_catalog.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';

/// Ce que contient un fichier de sauvegarde.
enum BackupKind {
  warband('Bande'),
  campaign('Campagne');

  const BackupKind(this.label);
  final String label;
}

/// Une bande du fichier : son état courant et ce que la base enregistre à
/// côté (id, date de création, campagne).
class BackupWarband {
  const BackupWarband({required this.id, required this.createdAt, required this.state, this.campaignId});

  final String id;
  final DateTime createdAt;
  final WarbandState state;

  /// Campagne du fichier où la bande est inscrite ; `null` pour une bande
  /// hors campagne ou retirée de la campagne.
  final String? campaignId;

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'campaignId': campaignId,
    'state': state.toJson(),
  };

  factory BackupWarband.fromJson(Map<String, Object?> json) => BackupWarband(
    id: json['id']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String),
    campaignId: json['campaignId'] as String?,
    state: WarbandState.fromJson(json['state']! as Map<String, Object?>),
  );
}

/// Fichier illisible ou incohérent : [message] est affiché au joueur.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Contenu d'un fichier de sauvegarde.
class BackupFile {
  const BackupFile({
    required this.kind,
    required this.exportedAt,
    required this.warbands,
    this.campaign,
    this.games = const [],
    this.snapshots = const [],
    this.freeGames = const [],
  });

  /// Identifie un fichier de cette application.
  static const formatId = 'feuille-de-bande/sauvegarde';

  /// Version du format. Un fichier d'une version plus récente est refusé.
  /// Version 2 : entrées de retrait (`retirement`) dans le journal.
  /// Version 3 : parties libres (`freeGames`) et sorts de départ
  /// (`starting`). Les fichiers des versions précédentes se lisent sans
  /// changement.
  /// Version 4 : journal d'or (`gold`) et réserve (`stash`) de la bande
  /// (V2-3) ; une application plus ancienne refuse le fichier plutôt que de
  /// perdre le trésor.
  /// Version 5 : blessures graves (`injury`) au journal, chef désigné
  /// (`leaderId`) et malepierre gardée (`wyrdstone`) (V2-4).
  /// Version 6 : francs-tireurs (`hiredSwords`, `hirePrice`) et entretien
  /// (`upkeep`, `warriorId` du journal d'or) (lot B).
  static const version = 6;

  final BackupKind kind;
  final DateTime exportedAt;

  /// Campagne exportée (pour [BackupKind.campaign]).
  final Campaign? campaign;

  /// Une seule bande pour [BackupKind.warband]. Pour une campagne : les
  /// bandes inscrites et celles qui y ont joué avant d'être retirées (leurs
  /// parties et instantanés y font référence).
  final List<BackupWarband> warbands;
  final List<CampaignGame> games;
  final List<WarbandSnapshot> snapshots;

  /// Parties libres des bandes du fichier (version 3, V2-1).
  final List<FreeGame> freeGames;

  /// Nom affiché : celui de la campagne ou de la bande.
  String get title => campaign?.name ?? warbands.first.state.name;

  Map<String, Object?> toJson() => {
    'format': formatId,
    'version': version,
    'kind': kind.name,
    'exportedAt': exportedAt.toIso8601String(),
    if (campaign case final c?) 'campaign': c.toJson(),
    'warbands': [for (final w in warbands) w.toJson()],
    'games': [for (final g in games) g.toJson()],
    'snapshots': [for (final s in snapshots) s.toJson()],
    'freeGames': [for (final g in freeGames) g.toJson()],
  };

  /// Texte du fichier, indenté pour rester lisible.
  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Lit un fichier. Lève [BackupException] s'il n'est pas un fichier de
  /// sauvegarde de cette application, s'il vient d'une version plus récente
  /// ou s'il est incohérent (voir [check]).
  static BackupFile decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const BackupException('Ce fichier n\'est pas un fichier JSON.');
    }
    if (json is! Map<String, Object?> || json['format'] != formatId) {
      throw const BackupException('Ce fichier n\'est pas une sauvegarde de cette application.');
    }
    final fileVersion = json['version'];
    if (fileVersion is! int || fileVersion > version) {
      throw const BackupException(
        'Ce fichier vient d\'une version plus récente de l\'application : mettez-la à jour pour l\'importer.',
      );
    }
    final BackupFile file;
    try {
      file = BackupFile(
        kind: BackupKind.values.byName(json['kind']! as String),
        exportedAt: DateTime.parse(json['exportedAt']! as String),
        campaign: switch (json['campaign']) {
          final Map<String, Object?> c => Campaign.fromJson(c),
          _ => null,
        },
        warbands: [for (final w in json['warbands']! as List) BackupWarband.fromJson(w as Map<String, Object?>)],
        games: [for (final g in (json['games'] ?? const []) as List) CampaignGame.fromJson(g as Map<String, Object?>)],
        snapshots: [
          for (final s in (json['snapshots'] ?? const []) as List) WarbandSnapshot.fromJson(s as Map<String, Object?>),
        ],
        freeGames: [
          for (final g in (json['freeGames'] ?? const []) as List) FreeGame.fromJson(g as Map<String, Object?>),
        ],
      );
    } catch (_) {
      // Champ manquant, mal typé ou valeur inconnue.
      throw const BackupException('Ce fichier de sauvegarde est incomplet ou abîmé.');
    }
    final problems = file.check();
    if (problems.isNotEmpty) throw BackupException(problems.join('\n'));
    return file;
  }

  /// Incohérences internes du fichier (références entre bandes, parties et
  /// instantanés). Vide si le fichier est cohérent.
  List<String> check() {
    final problems = <String>[];
    final warbandIds = {for (final w in warbands) w.id};
    if (warbandIds.length != warbands.length) problems.add('Une bande apparaît deux fois.');
    final freeGameIds = <String>{};
    for (final g in freeGames) {
      if (!warbandIds.contains(g.warbandId)) problems.add('Partie libre du ${g.date} : sa bande est absente.');
      if (!freeGameIds.add(g.id)) problems.add('Partie libre du ${g.date} : elle apparaît deux fois.');
    }
    switch (kind) {
      case BackupKind.warband:
        if (warbands.length != 1 || campaign != null || games.isNotEmpty || snapshots.isNotEmpty) {
          problems.add('Une sauvegarde de bande doit contenir une seule bande, sans campagne.');
        }
      case BackupKind.campaign:
        final campaign = this.campaign;
        if (campaign == null) {
          problems.add('La campagne est absente du fichier.');
          break;
        }
        for (final w in warbands) {
          if (w.campaignId != null && w.campaignId != campaign.id) {
            problems.add('La bande « ${w.state.name} » est inscrite à une autre campagne.');
          }
        }
        final gameIds = <String, int>{};
        final numbers = <int>{};
        for (final g in games) {
          final label = 'Partie ${g.number}';
          if (g.campaignId != campaign.id) problems.add('$label : elle appartient à une autre campagne.');
          if (gameIds.containsKey(g.id) || !numbers.add(g.number)) problems.add('$label : elle apparaît deux fois.');
          gameIds[g.id] = g.number;
          if (g.warbandIds.isEmpty) problems.add('$label : aucune bande engagée.');
          if (!warbandIds.containsAll(g.warbandIds)) problems.add('$label : une bande engagée est absente.');
          if (g.winnerId case final w? when !g.warbandIds.contains(w)) {
            problems.add('$label : le vainqueur n\'est pas une bande engagée.');
          }
        }
        final keys = <(String, int)>{};
        for (final s in snapshots) {
          final label = 'Instantané (partie ${s.gameNumber})';
          if (!warbandIds.contains(s.warbandId)) problems.add('$label : sa bande est absente.');
          if (s.campaignId != campaign.id) problems.add('$label : il appartient à une autre campagne.');
          if (!keys.add((s.warbandId, s.gameNumber))) problems.add('$label : il apparaît deux fois.');
          final expected = s.gameId == null ? 0 : gameIds[s.gameId];
          if (expected != s.gameNumber) problems.add('$label : sa partie est absente ou ne correspond pas.');
        }
    }
    return problems;
  }

  /// Références inconnues des règles installées (type de bande ou de
  /// guerrier, objet, option, compétence, sort, liste de compétences), par
  /// exemple pour un fichier venu d'une version aux règles différentes. Vide
  /// si toutes les bandes du fichier (et leurs instantanés) sont utilisables
  /// sans erreur par les écrans.
  List<String> unknownRules(RulesCatalog catalog) {
    final problems = <String>{};
    for (final state in [...warbands.map((w) => w.state), ...snapshots.map((s) => s.state)]) {
      final def = catalog.warband(state.typeId);
      if (def == null) {
        problems.add('« ${state.name} » : type de bande inconnu (${state.typeId}).');
        continue;
      }
      // [what] porte son adjectif accordé, ex. « option inconnue ».
      void unknown(String what, String id) => problems.add('« ${state.name} » : $what ($id).');
      bool knownSkill(String listId, String id) =>
          catalog.skillList(def, listId)?.skills.any((s) => s.id == id) ?? false;
      bool knownSpell(String id) => catalog.spellLists.values.any((l) => l.spells.any((s) => s.id == id));
      for (final s in state.stash) {
        for (final id in [s.item.item, ?s.item.baseItem]) {
          if (!catalog.equipment.containsKey(id)) unknown('objet inconnu', id);
        }
      }
      for (final w in [...state.allWarriors, ...state.hiredSwords]) {
        final type = def.warrior(w.typeId);
        if (type == null) {
          unknown('type de guerrier inconnu', w.typeId);
          continue;
        }
        for (final o in w.equipment) {
          for (final id in [o.item, ?o.baseItem]) {
            if (!catalog.equipment.containsKey(id)) unknown('objet inconnu', id);
          }
        }
        final options = type.options == null ? null : def.purchasableOptions[type.options!.list];
        for (final id in w.options) {
          if (!(options?.items.any((o) => o.id == id) ?? false)) unknown('option inconnue', id);
        }
        for (final a in w.advances) {
          switch (a) {
            case SkillGain(:final listId, :final skillId) when !knownSkill(listId, skillId):
              unknown('compétence inconnue', skillId);
            case SpellGain(:final spellId) when !knownSpell(spellId):
              unknown('sort inconnu', spellId);
            case Promotion(:final skillLists):
              for (final id in skillLists.where((id) => catalog.skillList(def, id) == null)) {
                unknown('liste de compétences inconnue', id);
              }
            default:
          }
        }
      }
    }
    return problems.toList();
  }

  /// Ids de bandes, de campagne, de parties et de guerriers du fichier, pour
  /// détecter ce qui existe déjà sur le téléphone.
  ({Set<String> campaigns, Set<String> warbands, Set<String> games, Set<String> warriors, Set<String> freeGames})
  get ids => (
    campaigns: {?campaign?.id},
    warbands: {for (final w in warbands) w.id},
    games: {for (final g in games) g.id},
    freeGames: {for (final g in freeGames) g.id},
    warriors: {
      for (final w in warbands) ...[...w.state.allWarriors, ...w.state.hiredSwords].map((x) => x.id),
      for (final s in snapshots) ...[...s.state.allWarriors, ...s.state.hiredSwords].map((x) => x.id),
    },
  );

  /// Copie du fichier avec de nouveaux ids partout (campagne, bandes,
  /// parties, guerriers, y compris dans les instantanés et le journal de
  /// progression), pour importer une copie à côté de l'original. Les noms de
  /// la campagne et des bandes reçoivent [suffix] ; les instantanés restent
  /// tels quels, hormis les ids.
  BackupFile withNewIds(String Function() newId, {String suffix = ''}) {
    final map = <String, String>{};
    String id(String old) => map.putIfAbsent(old, newId);
    String? idOrNull(String? old) => old == null ? null : id(old);

    Advance advance(Advance a) => switch (a) {
      ExperienceGain() => a.copyWith(gameId: idOrNull(a.gameId)),
      StatGain() => a.copyWith(gameId: idOrNull(a.gameId)),
      SkillGain() => a.copyWith(gameId: idOrNull(a.gameId)),
      SpellGain() => a.copyWith(gameId: idOrNull(a.gameId)),
      Promotion() => a.copyWith(gameId: idOrNull(a.gameId)),
      Retirement() => a.copyWith(gameId: idOrNull(a.gameId)),
      Injury() => a.copyWith(gameId: idOrNull(a.gameId)),
    };
    WarriorState warrior(WarriorState w) =>
        w.copyWith(id: id(w.id), advances: [for (final a in w.advances) advance(a)]);
    WarbandState state(WarbandState s) => s.copyWith(
      heroes: [for (final w in s.heroes) warrior(w)],
      henchmen: [for (final w in s.henchmen) warrior(w)],
      hiredSwords: [for (final w in s.hiredSwords) warrior(w)],
      gold: [for (final g in s.gold) g.copyWith(gameId: idOrNull(g.gameId), warriorId: idOrNull(g.warriorId))],
      leaderId: idOrNull(s.leaderId),
    );

    return BackupFile(
      kind: kind,
      exportedAt: exportedAt,
      campaign: campaign?.copyWith(id: id(campaign!.id), name: '${campaign!.name}$suffix'),
      warbands: [
        for (final w in warbands)
          BackupWarband(
            id: id(w.id),
            createdAt: w.createdAt,
            campaignId: idOrNull(w.campaignId),
            state: state(w.state).copyWith(name: '${w.state.name}$suffix'),
          ),
      ],
      games: [
        for (final g in games)
          g.copyWith(
            id: id(g.id),
            campaignId: id(g.campaignId),
            warbandIds: [for (final w in g.warbandIds) id(w)],
            winnerId: idOrNull(g.winnerId),
          ),
      ],
      snapshots: [
        for (final s in snapshots)
          s.copyWith(
            warbandId: id(s.warbandId),
            campaignId: id(s.campaignId),
            gameId: idOrNull(s.gameId),
            state: state(s.state),
          ),
      ],
      freeGames: [for (final g in freeGames) g.copyWith(id: id(g.id), warbandId: id(g.warbandId))],
    );
  }
}
