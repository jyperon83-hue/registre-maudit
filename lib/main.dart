import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/app.dart';

void main() {
  // Police Roboto embarquée pour le PDF (F18) : licence Apache 2.0, affichée
  // avec celles des paquets.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Roboto'], await rootBundle.loadString('assets/fonts/Roboto_LICENSE.txt'));
  });
  runApp(const ProviderScope(child: MordheimApp()));
}
