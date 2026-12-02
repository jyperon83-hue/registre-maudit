import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'rules_loader.dart';

/// Lit les fichiers de règles embarqués dans l'application (assets/rules/).
class AssetRulesSource implements RulesSource {
  AssetRulesSource([AssetBundle? bundle]) : _bundle = bundle ?? rootBundle;

  static const root = 'assets/rules';
  final AssetBundle _bundle;

  @override
  Future<String> read(String path) async {
    try {
      // cache: false — chaque fichier n'est lu qu'une fois, au démarrage.
      return await _bundle.loadString('$root/$path', cache: false);
    } on FlutterError {
      throw RulesFileNotFound(path);
    }
  }
}
