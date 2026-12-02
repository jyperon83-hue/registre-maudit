import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import 'screens/home_screen.dart';

class MordheimApp extends StatelessWidget {
  const MordheimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appTitle,
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      theme: ThemeData(colorSchemeSeed: const Color(0xFF6B4E2E), useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}
