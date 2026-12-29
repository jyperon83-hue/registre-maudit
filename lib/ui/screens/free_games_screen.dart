import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db_providers.dart';
import '../../data/ids.dart';
import '../../domain/models/campaign/free_game.dart';
import '../../l10n/strings.dart';
import '../widgets/dialogs.dart';

/// Parties libres d'une bande (V2-1, SPEC §6.3) : jouées hors campagne,
/// seulement notées. Elles ne modifient ni la bande, ni sa valeur, ni son
/// historique de progression.
class FreeGamesScreen extends ConsumerWidget {
  const FreeGamesScreen({super.key, required this.warbandId, required this.warbandName});

  final String warbandId;
  final String warbandName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final games = ref.watch(freeGamesProvider(warbandId));
    return Scaffold(
      appBar: AppBar(title: Text('${Strings.freeGames} · $warbandName')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text(Strings.addFreeGame),
        onPressed: () async {
          final game = await showDialog<FreeGame>(
            context: context,
            builder: (_) => _FreeGameDialog(warbandId: warbandId),
          );
          if (game != null) await ref.read(freeGameRepositoryProvider).insert(game);
        },
      ),
      body: games.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (games) => ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            const Padding(padding: EdgeInsets.all(16), child: Text(Strings.freeGamesIntro)),
            if (games.isEmpty) const ListTile(title: Text(Strings.noFreeGame)),
            for (final g in games)
              ListTile(
                leading: Icon(switch (g.result) {
                  FreeGameResult.win => Icons.emoji_events_outlined,
                  FreeGameResult.loss => Icons.close,
                  FreeGameResult.draw => Icons.drag_handle,
                  null => Icons.sports_esports_outlined,
                }),
                title: Text([Strings.date(g.date), if (g.opponent.isNotEmpty) 'contre ${g.opponent}'].join(' · ')),
                subtitle: Text([?g.result?.label, if (g.notes.isNotEmpty) g.notes].join('\n')),
                trailing: IconButton(
                  tooltip: Strings.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: Strings.deleteFreeGame,
                      message: [Strings.date(g.date), if (g.opponent.isNotEmpty) g.opponent].join(' · '),
                      confirmLabel: Strings.delete,
                    );
                    if (ok) await ref.read(freeGameRepositoryProvider).delete(g.id);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Saisie d'une partie libre : date, adversaire, résultat, remarques.
class _FreeGameDialog extends StatefulWidget {
  const _FreeGameDialog({required this.warbandId});
  final String warbandId;

  @override
  State<_FreeGameDialog> createState() => _FreeGameDialogState();
}

class _FreeGameDialogState extends State<_FreeGameDialog> {
  var _date = DateUtils.dateOnly(DateTime.now());
  FreeGameResult? _result;
  final _opponent = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _opponent.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(Strings.addFreeGame),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(Strings.date(_date)),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          TextField(
            controller: _opponent,
            decoration: const InputDecoration(labelText: Strings.opponent),
          ),
          const SizedBox(height: 12),
          Text(Strings.result, style: Theme.of(context).textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final r in FreeGameResult.values)
                ChoiceChip(
                  label: Text(r.label),
                  selected: _result == r,
                  onSelected: (on) => setState(() => _result = on ? r : null),
                ),
            ],
          ),
          TextField(
            controller: _notes,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: Strings.notes),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          FreeGame(
            id: newId(),
            warbandId: widget.warbandId,
            date: _date,
            opponent: _opponent.text.trim(),
            result: _result,
            notes: _notes.text.trim(),
          ),
        ),
        child: const Text(Strings.save),
      ),
    ],
  );
}
