import 'package:flutter_test/flutter_test.dart';
import 'package:mordheim_app/data/rules/json_schema_validator.dart';

List<String> check(Map<String, Object?> schema, Object? doc) =>
    JsonSchemaValidator(schema).validate(doc).map((v) => v.toString()).toList();

void main() {
  group('JsonSchemaValidator', () {
    test('document conforme : aucune erreur', () {
      expect(
        check(
          {
            'type': 'object',
            'required': ['a'],
            'properties': {
              'a': {'type': 'integer'},
            },
          },
          {'a': 1},
        ),
        isEmpty,
      );
    });

    test('type incorrect', () {
      expect(
        check(
          {
            'properties': {
              'cost': {'type': 'integer'},
            },
          },
          {'cost': '60'},
        ),
        ['cost : type attendu : entier, reçu : texte « 60 »'],
      );
    });

    test('type multiple et null', () {
      final schema = {
        'type': ['integer', 'null'],
      };
      expect(check(schema, null), isEmpty);
      expect(check(schema, 3), isEmpty);
      expect(check(schema, true), ['type attendu : entier ou null, reçu : booléen true']);
    });

    test('un nombre à virgule entier compte comme entier', () {
      expect(check({'type': 'integer'}, 2.0), isEmpty);
      expect(check({'type': 'integer'}, 2.5), hasLength(1));
    });

    test('champ obligatoire manquant', () {
      expect(
        check({
          'required': ['id'],
        }, <String, Object?>{}),
        ['champ obligatoire manquant : « id »'],
      );
    });

    test('champ inconnu refusé avec additionalProperties: false', () {
      expect(
        check(
          {
            'properties': {'cost': {}},
            'additionalProperties': false,
          },
          {'coust': 1},
        ),
        ['champ inconnu : « coust »'],
      );
    });

    test('additionalProperties en schéma', () {
      expect(
        check(
          {
            'additionalProperties': {'type': 'string'},
          },
          {'x': 'a', 'y': 1},
        ),
        ['y : type attendu : texte, reçu : entier 1'],
      );
    });

    test('enum et const', () {
      expect(
        check({
          'enum': ['core', '1a'],
        }, '3z'),
        ['valeur « 3z » non autorisée (valeurs possibles : « core », « 1a »)'],
      );
      expect(check({'const': 1}, 2), ['valeur attendue : 1, reçu : 2']);
    });

    test('minimum, maximum', () {
      expect(check({'minimum': 0}, -5), ['doit être supérieur ou égal à 0 (reçu : -5)']);
      expect(check({'maximum': 10}, 11), ['doit être inférieur ou égal à 10 (reçu : 11)']);
      expect(check({'minimum': 0}, 'texte'), isEmpty, reason: 'minimum ne s\'applique qu\'aux nombres');
    });

    test('minLength et pattern', () {
      expect(check({'minLength': 1}, ''), ['ne doit pas être vide']);
      expect(check({'minLength': 3}, 'ab'), ['doit contenir au moins 3 caractères']);
      expect(check({'pattern': r'^[a-z_]+$'}, 'Épée'), ['format invalide : « Épée » (motif attendu : ^[a-z_]+\$)']);
    });

    test('listes : items, minItems, uniqueItems, chemins indexés', () {
      final schema = {
        'items': {'type': 'integer'},
        'minItems': 2,
        'uniqueItems': true,
      };
      expect(check(schema, [1]), ['doit contenir au moins 2 élément(s) (reçu : 1)']);
      expect(check(schema, [1, 1]), ['valeur en double : 1']);
      expect(
        check(
          {
            'properties': {'l': schema},
          },
          {
            'l': [1, 'x'],
          },
        ),
        ['l[1] : type attendu : entier, reçu : texte « x »'],
      );
    });

    test(r'$ref vers $defs', () {
      final schema = {
        'properties': {
          'a': {r'$ref': r'#/$defs/pos'},
        },
        r'$defs': {
          'pos': {'type': 'integer', 'minimum': 1},
        },
      };
      expect(check(schema, {'a': 0}), ['a : doit être supérieur ou égal à 1 (reçu : 0)']);
    });

    test('schéma booléen false', () {
      expect(
        check(
          {
            'additionalProperties': false,
            'properties': {'a': false},
          },
          {'a': 1},
        ),
        ['a : valeur interdite à cet endroit'],
      );
    });

    test('un mot-clé non pris en charge est refusé à la construction', () {
      expect(() => JsonSchemaValidator({'oneOf': []}), throwsA(isA<SchemaDefinitionError>()));
      expect(
        () => JsonSchemaValidator({
          'properties': {
            'a': {'format': 'date'},
          },
        }),
        throwsA(isA<SchemaDefinitionError>()),
      );
    });

    test(r'une $ref introuvable est refusée à la construction', () {
      expect(() => JsonSchemaValidator({r'$ref': r'#/$defs/absent'}), throwsA(isA<SchemaDefinitionError>()));
      expect(() => JsonSchemaValidator({r'$ref': 'autre.json'}), throwsA(isA<SchemaDefinitionError>()));
    });

    test('fromString refuse une racine non objet', () {
      expect(() => JsonSchemaValidator.fromString('[]'), throwsA(isA<SchemaDefinitionError>()));
    });
  });
}
