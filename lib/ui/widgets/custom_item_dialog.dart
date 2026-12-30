// Artefact ou objet de quête saisi par le joueur (retours de test du
// 30/12/2026) : un nom et une description, gratuit, sans jet de rareté.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engine/creation_actions.dart';
import '../../l10n/strings.dart';
import 'editor_actions.dart';

/// Demande le nom et la description d'un objet libre, puis le donne au
/// guerrier [warriorId] (ou le met en réserve s'il est `null`).
Future<void> addCustomItem(BuildContext context, WidgetRef ref, String warbandId, {String? warriorId}) async {
  final entry = await showDialog<({String name, String note})>(
    context: context,
    builder: (_) => const _CustomItemDialog(),
  );
  if (entry == null || !context.mounted) return;
  await runAction(
    context,
    ref,
    warbandId,
    AddCustomItem(warriorId: warriorId, name: entry.name, note: entry.note),
    '${Strings.customItem} : ${entry.name}',
  );
}

class _CustomItemDialog extends StatefulWidget {
  const _CustomItemDialog();

  @override
  State<_CustomItemDialog> createState() => _CustomItemDialogState();
}

class _CustomItemDialogState extends State<_CustomItemDialog> {
  final _name = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(Strings.customItem),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(Strings.customItemHint),
        TextField(
          key: const Key('customItemName'),
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: Strings.customItemName),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('customItemNote'),
          controller: _note,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: Strings.customItemNote),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
      FilledButton(
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (name: _name.text.trim(), note: _note.text.trim())),
        child: const Text(Strings.confirm),
      ),
    ],
  );
}
