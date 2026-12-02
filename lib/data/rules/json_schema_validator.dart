/// Validateur JSON Schema minimal, avec des messages d'erreur en français.
///
/// Il ne couvre que le sous-ensemble de mots-clés utilisés par les schémas de
/// `assets/rules/schema/` (brouillon 2020-12) :
/// `type`, `properties`, `required`, `additionalProperties`, `items`,
/// `minItems`, `uniqueItems`, `enum`, `const`, `minimum`, `maximum`,
/// `minLength`, `pattern`, `$ref` (local, `#/$defs/...`) et `$defs`.
/// Les mots-clés d'annotation (`$schema`, `$id`, `title`, `description`) sont
/// ignorés.
///
/// Un mot-clé inconnu dans un schéma lève une [SchemaDefinitionError] dès la
/// construction : on ne veut pas qu'une contrainte soit silencieusement ignorée.
library;

import 'dart:convert';

/// Une erreur de validation d'un document JSON.
class SchemaViolation {
  const SchemaViolation(this.path, this.message);

  /// Chemin lisible de la valeur fautive, ex. `heroes[0].cost`.
  /// Chaîne vide pour la racine du document.
  final String path;

  /// Message en français.
  final String message;

  @override
  String toString() => path.isEmpty ? message : '$path : $message';
}

/// Le schéma lui-même est mal formé ou utilise un mot-clé non pris en charge.
class SchemaDefinitionError extends Error {
  SchemaDefinitionError(this.message);
  final String message;
  @override
  String toString() => 'Schéma JSON invalide : $message';
}

class JsonSchemaValidator {
  JsonSchemaValidator(Map<String, Object?> schema) : _root = _normalize(schema) as Map<String, Object?> {
    _checkKeywords(_root, '#');
  }

  /// Construit un validateur à partir du texte d'un schéma.
  factory JsonSchemaValidator.fromString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, Object?>) {
      throw SchemaDefinitionError('la racine doit être un objet');
    }
    return JsonSchemaValidator(decoded);
  }

  final Map<String, Object?> _root;

  /// Copie le schéma en `Map<String, Object?>` à tous les niveaux, pour accepter
  /// aussi bien un schéma décodé que des littéraux Dart.
  static Object? _normalize(Object? node) => switch (node) {
    Map() => {for (final e in node.entries) e.key as String: _normalize(e.value)},
    List() => [for (final v in node) _normalize(v)],
    _ => node,
  };

  static const _annotations = {r'$schema', r'$id', 'title', 'description'};
  static const _keywords = {
    'type',
    'properties',
    'required',
    'additionalProperties',
    'items',
    'minItems',
    'uniqueItems',
    'enum',
    'const',
    'minimum',
    'maximum',
    'minLength',
    'pattern',
    r'$ref',
    r'$defs',
  };

  /// Valide [document] et renvoie toutes les erreurs trouvées (liste vide si
  /// le document est conforme).
  List<SchemaViolation> validate(Object? document) {
    final out = <SchemaViolation>[];
    _validate(_root, document, '', out);
    return out;
  }

  // ---------------------------------------------------------------------------
  // Contrôle du schéma
  // ---------------------------------------------------------------------------

  void _checkKeywords(Object? schema, String where) {
    if (schema is bool) return;
    if (schema is! Map<String, Object?>) {
      throw SchemaDefinitionError('$where : un schéma doit être un objet');
    }
    for (final key in schema.keys) {
      if (!_keywords.contains(key) && !_annotations.contains(key)) {
        throw SchemaDefinitionError('$where : mot-clé non pris en charge « $key »');
      }
    }
    final props = schema['properties'];
    if (props is Map<String, Object?>) {
      props.forEach((k, v) => _checkKeywords(v, '$where/properties/$k'));
    }
    final defs = schema[r'$defs'];
    if (defs is Map<String, Object?>) {
      defs.forEach((k, v) => _checkKeywords(v, '$where/\$defs/$k'));
    }
    final additional = schema['additionalProperties'];
    if (additional != null) _checkKeywords(additional, '$where/additionalProperties');
    final items = schema['items'];
    if (items != null) _checkKeywords(items, '$where/items');
    final ref = schema[r'$ref'];
    if (ref != null) _resolve(ref, where);
  }

  Map<String, Object?> _resolve(Object? ref, String where) {
    if (ref is! String || !ref.startsWith(r'#/$defs/')) {
      throw SchemaDefinitionError('$where : seules les références « #/\$defs/... » sont prises en charge');
    }
    final name = ref.substring(r'#/$defs/'.length);
    final defs = _root[r'$defs'];
    final target = defs is Map<String, Object?> ? defs[name] : null;
    if (target is! Map<String, Object?>) {
      throw SchemaDefinitionError('$where : référence introuvable « $ref »');
    }
    return target;
  }

  // ---------------------------------------------------------------------------
  // Validation d'un document
  // ---------------------------------------------------------------------------

  void _validate(Object? schema, Object? value, String path, List<SchemaViolation> out) {
    if (schema == true) return;
    if (schema == false) {
      out.add(SchemaViolation(path, 'valeur interdite à cet endroit'));
      return;
    }
    final s = schema as Map<String, Object?>;

    if (s.containsKey(r'$ref')) {
      _validate(_resolve(s[r'$ref'], path), value, path, out);
    }

    if (s.containsKey('type')) {
      final raw = s['type'];
      final types = raw is List ? raw.cast<String>() : [raw as String];
      if (!types.any((t) => _hasType(value, t))) {
        out.add(
          SchemaViolation(
            path,
            'type attendu : ${types.map(_typeLabel).join(' ou ')}, '
            'reçu : ${_describe(value)}',
          ),
        );
        return; // Les autres contrôles n'ont pas de sens sur un mauvais type.
      }
    }

    if (s.containsKey('const') && !_jsonEquals(s['const'], value)) {
      out.add(SchemaViolation(path, 'valeur attendue : ${_show(s['const'])}, reçu : ${_show(value)}'));
    }

    if (s.containsKey('enum')) {
      final allowed = s['enum'] as List;
      if (!allowed.any((a) => _jsonEquals(a, value))) {
        out.add(
          SchemaViolation(
            path,
            'valeur ${_show(value)} non autorisée (valeurs possibles : '
            '${allowed.map(_show).join(', ')})',
          ),
        );
      }
    }

    if (value is num) {
      final min = s['minimum'] as num?;
      final max = s['maximum'] as num?;
      if (min != null && value < min) {
        out.add(SchemaViolation(path, 'doit être supérieur ou égal à $min (reçu : $value)'));
      }
      if (max != null && value > max) {
        out.add(SchemaViolation(path, 'doit être inférieur ou égal à $max (reçu : $value)'));
      }
    }

    if (value is String) {
      final minLength = s['minLength'] as int?;
      if (minLength != null && value.length < minLength) {
        out.add(
          SchemaViolation(
            path,
            minLength == 1 ? 'ne doit pas être vide' : 'doit contenir au moins $minLength caractères',
          ),
        );
      }
      final pattern = s['pattern'] as String?;
      if (pattern != null && !RegExp(pattern).hasMatch(value)) {
        out.add(SchemaViolation(path, 'format invalide : ${_show(value)} (motif attendu : $pattern)'));
      }
    }

    if (value is List) {
      final minItems = s['minItems'] as int?;
      if (minItems != null && value.length < minItems) {
        out.add(SchemaViolation(path, 'doit contenir au moins $minItems élément(s) (reçu : ${value.length})'));
      }
      if (s['uniqueItems'] == true) {
        final seen = <String>{};
        for (final item in value) {
          if (!seen.add(jsonEncode(item))) {
            out.add(SchemaViolation(path, 'valeur en double : ${_show(item)}'));
          }
        }
      }
      final items = s['items'];
      if (items != null) {
        for (var i = 0; i < value.length; i++) {
          _validate(items, value[i], '$path[$i]', out);
        }
      }
    }

    if (value is Map) {
      final map = value.cast<String, Object?>();
      final required = (s['required'] as List?)?.cast<String>() ?? const [];
      for (final key in required) {
        if (!map.containsKey(key)) {
          out.add(SchemaViolation(path, 'champ obligatoire manquant : « $key »'));
        }
      }
      final props = (s['properties'] as Map?)?.cast<String, Object?>() ?? const {};
      final additional = s['additionalProperties'];
      for (final entry in map.entries) {
        final childPath = path.isEmpty ? entry.key : '$path.${entry.key}';
        if (props.containsKey(entry.key)) {
          _validate(props[entry.key], entry.value, childPath, out);
        } else if (additional == false) {
          out.add(SchemaViolation(path, 'champ inconnu : « ${entry.key} »'));
        } else if (additional != null) {
          _validate(additional, entry.value, childPath, out);
        }
      }
    }
  }

  static bool _hasType(Object? value, String type) => switch (type) {
    'object' => value is Map,
    'array' => value is List,
    'string' => value is String,
    'integer' => value is int || (value is double && value == value.truncateToDouble()),
    'number' => value is num,
    'boolean' => value is bool,
    'null' => value == null,
    _ => throw SchemaDefinitionError('type inconnu « $type »'),
  };

  static String _typeLabel(String type) => switch (type) {
    'object' => 'objet',
    'array' => 'liste',
    'string' => 'texte',
    'integer' => 'entier',
    'number' => 'nombre',
    'boolean' => 'booléen',
    'null' => 'null',
    _ => type,
  };

  static String _describe(Object? value) => switch (value) {
    null => 'null',
    Map() => 'objet',
    List() => 'liste',
    String() => 'texte ${_show(value)}',
    bool() => 'booléen $value',
    int() => 'entier $value',
    num() => 'nombre $value',
    _ => value.runtimeType.toString(),
  };

  static String _show(Object? value) {
    if (value is String) return '« $value »';
    final text = jsonEncode(value);
    return text.length > 60 ? '${text.substring(0, 57)}...' : text;
  }

  static bool _jsonEquals(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
}
