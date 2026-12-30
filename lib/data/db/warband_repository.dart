// Lecture et écriture des bandes du joueur.
//
// Une bande est toujours enregistrée en entier, dans une transaction : soit
// tout l'état est écrit, soit rien (SPEC §5.5 : aucune perte de données).

import 'package:drift/drift.dart';

import '../../domain/models/rules/stat.dart';
import '../../domain/models/warband/advance.dart';
import '../../domain/models/warband/warband_state.dart';
import 'app_database.dart';

/// Bande enregistrée : son identifiant, sa date de création, sa campagne et
/// son état.
class StoredWarband {
  const StoredWarband({
    required this.id,
    required this.createdAt,
    required this.state,
    this.campaignId,
    this.owner,
    this.ownerDevice,
  });
  final String id;
  final DateTime createdAt;
  final WarbandState state;

  /// Campagne de rattachement (F14), facultative.
  final String? campaignId;

  /// Lot D : joueur propriétaire d'une bande reçue d'un autre téléphone, en
  /// lecture seule. `null` : bande du joueur de ce téléphone.
  final String? owner;

  /// Lot D : appareil propriétaire d'une bande reçue.
  final String? ownerDevice;

  /// Copie reçue d'un autre joueur : consultable, jamais modifiable ici.
  bool get isRemote => ownerDevice != null;
}

class WarbandRepository {
  WarbandRepository(this.db);
  final AppDatabase db;

  /// Enregistre une nouvelle bande ([owner] et [ownerDevice] : copie reçue
  /// d'un autre joueur, lot D).
  Future<void> create(
    String id,
    WarbandState state, {
    DateTime? createdAt,
    String? campaignId,
    String? owner,
    String? ownerDevice,
  }) => db.transaction(() async {
    await db
        .into(db.warbands)
        .insert(
          WarbandsCompanion.insert(
            id: id,
            typeId: state.typeId,
            name: state.name,
            startingGold: state.startingGold,
            createdAt: createdAt ?? DateTime.now(),
            campaignId: Value(campaignId),
            leaderId: Value(state.leaderId),
            wyrdstone: Value(state.wyrdstone),
            owner: Value(owner),
            ownerDevice: Value(ownerDevice),
          ),
        );
    await _writeWarriors(id, state);
  });

  /// Remplace l'état enregistré d'une bande (sans toucher à sa campagne).
  Future<void> save(String id, WarbandState state) => db.transaction(() async {
    final updated = await (db.update(db.warbands)..where((w) => w.id.equals(id))).write(
      WarbandsCompanion(
        typeId: Value(state.typeId),
        name: Value(state.name),
        startingGold: Value(state.startingGold),
        leaderId: Value(state.leaderId),
        wyrdstone: Value(state.wyrdstone),
      ),
    );
    if (updated != 1) throw StateError('Bande introuvable : $id');
    // Objets, options et journal sont supprimés en cascade avec les guerriers.
    await (db.delete(db.warriors)..where((w) => w.warbandId.equals(id))).go();
    await (db.delete(db.warbandGold)..where((g) => g.warbandId.equals(id))).go();
    await (db.delete(db.warbandStash)..where((s) => s.warbandId.equals(id))).go();
    await _writeWarriors(id, state);
  });

  Future<void> delete(String id) => (db.delete(db.warbands)..where((w) => w.id.equals(id))).go();

  Future<StoredWarband?> load(String id) async {
    final row = await (db.select(db.warbands)..where((w) => w.id.equals(id))).getSingleOrNull();
    return row == null ? null : _read(row);
  }

  /// Bandes actives du joueur, de la plus récente à la plus ancienne, mises à
  /// jour à chaque modification. Les copies reçues d'autres joueurs (lot D)
  /// n'y figurent pas : elles se consultent depuis leur campagne.
  Stream<List<StoredWarband>> watchAll() {
    final query = db.select(db.warbands)
      ..where((w) => w.status.equals('active') & w.ownerDevice.isNull())
      ..orderBy([(w) => OrderingTerm.desc(w.createdAt)]);
    // Toute écriture sur les tables liées relance la lecture.
    return query.watch().asyncMap((rows) => Future.wait(rows.map(_read)));
  }

  Future<StoredWarband> _read(WarbandRow row) async {
    final warriors =
        await (db.select(db.warriors)
              ..where((w) => w.warbandId.equals(row.id))
              ..orderBy([(w) => OrderingTerm.asc(w.position)]))
            .get();
    final ids = warriors.map((w) => w.id).toList();
    final items =
        await (db.select(db.warriorItems)
              ..where((i) => i.warriorId.isIn(ids))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    final options =
        await (db.select(db.warriorOptions)
              ..where((o) => o.warriorId.isIn(ids))
              ..orderBy([(o) => OrderingTerm.asc(o.position)]))
            .get();
    final advances =
        await (db.select(db.advances)
              ..where((a) => a.warriorId.isIn(ids))
              ..orderBy([(a) => OrderingTerm.asc(a.position)]))
            .get();

    final gold =
        await (db.select(db.warbandGold)
              ..where((g) => g.warbandId.equals(row.id))
              ..orderBy([(g) => OrderingTerm.asc(g.position)]))
            .get();
    final stash =
        await (db.select(db.warbandStash)
              ..where((s) => s.warbandId.equals(row.id))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get();

    WarriorState toState(WarriorRow w) => WarriorState(
      id: w.id,
      typeId: w.typeId,
      name: w.name,
      size: w.size,
      startingXp: w.xp,
      equipment: [
        for (final i in items.where((i) => i.warriorId == w.id))
          OwnedItem(item: i.item, pair: i.pair, baseItem: i.baseItem, name: i.name, note: i.note),
      ],
      options: [for (final o in options.where((o) => o.warriorId == w.id)) o.optionId],
      advances: [for (final a in advances.where((a) => a.warriorId == w.id)) _toAdvance(a)],
      hirePrice: w.hirePrice,
    );

    return StoredWarband(
      id: row.id,
      createdAt: row.createdAt,
      campaignId: row.campaignId,
      owner: row.owner,
      ownerDevice: row.ownerDevice,
      state: WarbandState(
        typeId: row.typeId,
        name: row.name,
        startingGold: row.startingGold,
        leaderId: row.leaderId,
        wyrdstone: row.wyrdstone,
        heroes: [for (final w in warriors.where((w) => w.isHero)) toState(w)],
        henchmen: [for (final w in warriors.where((w) => !w.isHero && !w.hiredSword)) toState(w)],
        hiredSwords: [for (final w in warriors.where((w) => w.hiredSword)) toState(w)],
        gold: [
          for (final g in gold)
            GoldEntry(
              date: g.date,
              gameId: g.gameId,
              kind: GoldKind.values.byName(g.kind),
              amount: g.amount,
              label: g.label,
              warriorId: g.warriorId,
            ),
        ],
        stash: [
          for (final s in stash)
            StashedItem(
              item: OwnedItem(item: s.item, pair: s.pair, baseItem: s.baseItem, name: s.name, note: s.note),
              baseCost: s.baseCost,
            ),
        ],
      ),
    );
  }

  Future<void> _writeWarriors(String warbandId, WarbandState state) async {
    for (final (i, g) in state.gold.indexed) {
      await db
          .into(db.warbandGold)
          .insert(
            WarbandGoldCompanion.insert(
              warbandId: warbandId,
              position: i,
              date: g.date,
              gameId: Value(g.gameId),
              kind: g.kind.name,
              amount: g.amount,
              label: Value(g.label),
              warriorId: Value(g.warriorId),
            ),
          );
    }
    for (final (i, s) in state.stash.indexed) {
      await db
          .into(db.warbandStash)
          .insert(
            WarbandStashCompanion.insert(
              warbandId: warbandId,
              position: i,
              item: s.item.item,
              pair: Value(s.item.pair),
              baseItem: Value(s.item.baseItem),
              name: Value(s.item.name),
              note: Value(s.item.note),
              baseCost: s.baseCost,
            ),
          );
    }
    var position = 0;
    for (final (w, isHero, hired) in [
      for (final h in state.heroes) (h, true, false),
      for (final h in state.henchmen) (h, false, false),
      for (final h in state.hiredSwords) (h, false, true),
    ]) {
      await db
          .into(db.warriors)
          .insert(
            WarriorsCompanion.insert(
              id: w.id,
              warbandId: warbandId,
              typeId: w.typeId,
              name: w.name,
              isHero: isHero,
              size: w.size,
              xp: w.startingXp,
              position: position++,
              hiredSword: Value(hired),
              hirePrice: Value(w.hirePrice),
            ),
          );
      for (final (i, item) in w.equipment.indexed) {
        await db
            .into(db.warriorItems)
            .insert(
              WarriorItemsCompanion.insert(
                warriorId: w.id,
                position: i,
                item: item.item,
                pair: Value(item.pair),
                baseItem: Value(item.baseItem),
                name: Value(item.name),
                note: Value(item.note),
              ),
            );
      }
      for (final (i, option) in w.options.indexed) {
        await db
            .into(db.warriorOptions)
            .insert(WarriorOptionsCompanion.insert(warriorId: w.id, position: i, optionId: option));
      }
      for (final (i, advance) in w.advances.indexed) {
        await db.into(db.advances).insert(_toRow(w.id, i, advance));
      }
    }
  }

  static AdvancesCompanion _toRow(String warriorId, int position, Advance a) {
    final row = AdvancesCompanion.insert(
      warriorId: warriorId,
      position: position,
      kind: switch (a) {
        ExperienceGain() => 'experience',
        StatGain() => 'stat',
        SkillGain() => 'skill',
        SpellGain() => 'spell',
        Promotion() => 'promotion',
        Retirement() => 'retirement',
        Injury() => 'injury',
      },
      date: a.date,
      gameId: Value(a.gameId),
    );
    return switch (a) {
      ExperienceGain(:final xp) => row.copyWith(xp: Value(xp)),
      StatGain(:final stat, :final value) => row.copyWith(stat: Value(stat.key), gain: Value(value)),
      SkillGain(:final skillId, :final listId) => row.copyWith(refId: Value(skillId), lists: Value(listId)),
      // Sort de départ (V2-1) : `gain` vaut 1.
      SpellGain(:final spellId, :final starting) => row.copyWith(
        refId: Value(spellId),
        gain: Value(starting ? 1 : null),
      ),
      Promotion(:final skillLists) => row.copyWith(lists: Value(skillLists.join(','))),
      Retirement(:final count, :final reason) => row.copyWith(gain: Value(count), refId: Value(reason.name)),
      Injury(:final name, :final stat, :final value, :final text) => row.copyWith(
        refId: Value(name),
        stat: Value(stat?.key),
        gain: Value(value),
        lists: Value(text),
      ),
    };
  }

  static Advance _toAdvance(AdvanceRow r) => switch (r.kind) {
    'experience' => Advance.experience(date: r.date, gameId: r.gameId, xp: r.xp!),
    'stat' => Advance.stat(date: r.date, gameId: r.gameId, stat: Stat.fromKey(r.stat!)!, value: r.gain!),
    'skill' => Advance.skill(date: r.date, gameId: r.gameId, skillId: r.refId!, listId: r.lists!),
    'spell' => Advance.spell(date: r.date, gameId: r.gameId, spellId: r.refId!, starting: r.gain == 1),
    'promotion' => Advance.promotion(date: r.date, gameId: r.gameId, skillLists: r.lists!.split(',')),
    'retirement' => Advance.retirement(
      date: r.date,
      gameId: r.gameId,
      count: r.gain!,
      reason: RetirementReason.values.byName(r.refId!),
    ),
    'injury' => Advance.injury(
      date: r.date,
      gameId: r.gameId,
      name: r.refId!,
      stat: r.stat == null ? null : Stat.fromKey(r.stat!),
      value: r.gain ?? 0,
      text: r.lists ?? '',
    ),
    _ => throw StateError('Entrée de journal inconnue : ${r.kind}'),
  };
}
