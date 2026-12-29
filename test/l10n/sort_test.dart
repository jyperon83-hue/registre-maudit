import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/l10n/sort.dart';

void main() {
  test('tri alphabétique sans accents ni casse', () {
    final names = ['Elfes noirs', 'Éclaireurs impériaux', 'école', 'Amazones', 'Œil', 'Orques noirs'];
    expect(names..sort(compareFr), ['Amazones', 'Éclaireurs impériaux', 'école', 'Elfes noirs', 'Œil', 'Orques noirs']);
  });
}
