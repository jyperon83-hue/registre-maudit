import 'dart:math';

final _random = Random.secure();

/// Identifiant aléatoire (128 bits en hexadécimal), unique en pratique, pour
/// les bandes et les guerriers.
String newId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
