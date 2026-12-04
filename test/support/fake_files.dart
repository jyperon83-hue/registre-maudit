import 'dart:typed_data';

import 'package:mordheim_app/ui/state/export.dart';

/// Fichiers partagés et fichier à « choisir », sans passer par le système.
class FakeFiles implements FileGateway {
  final shared = <({String name, String mimeType, Uint8List bytes})>[];

  /// Contenu renvoyé au prochain choix de fichier ; `null` = choix annulé.
  Uint8List? toPick;

  @override
  Future<void> share(Uint8List bytes, {required String fileName, required String mimeType}) async =>
      shared.add((name: fileName, mimeType: mimeType, bytes: bytes));

  @override
  Future<Uint8List?> pick() async => toPick;
}
