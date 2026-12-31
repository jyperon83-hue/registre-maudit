// Règles d'architecture vérifiées sur le code source.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fichiers Dart écrits à la main (hors code généré) sous [dir].
Iterable<File> sources(String dir) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart') && !f.path.endsWith('.freezed.dart'));

void main() {
  test('aucun dé lancé par l\'application (SPEC §2.3, §4)', () {
    // Le seul hasard autorisé : les identifiants aléatoires des guerriers.
    final offenders = [
      for (final file in sources('lib'))
        if (!file.path.replaceAll(r'\', '/').endsWith('lib/data/ids.dart') &&
            RegExp(r'\bRandom\b|nextInt|nextDouble').hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
  });

  test('le domaine est en Dart pur (aucun import Flutter)', () {
    final offenders = [
      for (final file in sources('lib/domain'))
        if (file.readAsStringSync().contains('package:flutter')) file.path,
    ];
    expect(offenders, isEmpty);
  });
}
