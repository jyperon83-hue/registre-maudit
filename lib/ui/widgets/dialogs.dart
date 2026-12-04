import 'package:flutter/material.dart';

import '../../l10n/strings.dart';

/// Demande une confirmation (SPEC §4 : toute action qui dépense de l'or ou
/// retire un guerrier est confirmée).
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(Strings.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(confirmLabel ?? Strings.confirm)),
      ],
    ),
  );
  return result ?? false;
}

/// Saisie d'un texte (ex. renommer). Renvoie `null` si annulé.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String label = Strings.name,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(title: title, initial: initial, label: label),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.initial, required this.label});
  final String title;
  final String initial;
  final String label;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(labelText: widget.label),
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (value) => Navigator.pop(context, value.trim()),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.cancel)),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text(Strings.confirm),
      ),
    ],
  );
}

/// Message d'erreur de règle (action refusée).
void showRuleErrors(BuildContext context, List<Object> violations) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(violations.join('\n'))));
}

/// Message à lire (plusieurs lignes possibles), avec un seul bouton.
Future<void> showMessage(BuildContext context, {required String title, required String message}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: SingleChildScrollView(child: Text(message)),
    actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text(Strings.ok))],
  ),
);
