// Tri alphabétique en français : sans tenir compte des accents ni de la
// casse (« Éclaireurs » se range avec les E).

const _accents = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'í': 'i',
  'ô': 'o',
  'ö': 'o',
  'ó': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ú': 'u',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
};

/// Clé de tri : minuscules, sans accents.
String sortKey(String text) => text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Compare deux textes pour un tri alphabétique français.
int compareFr(String a, String b) {
  final byKey = sortKey(a).compareTo(sortKey(b));
  return byKey != 0 ? byKey : a.compareTo(b);
}
