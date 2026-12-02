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
