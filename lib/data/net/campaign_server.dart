// Serveur de l'organisateur d'une campagne partagée (lot D, SPEC §6.4).
// Protocole dans `protocol.dart`. Le serveur ne contient aucune règle : il
// vérifie le code, lit et écrit le JSON, et confie le reste à [HostHandler].

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/models/campaign/shared_campaign.dart';
import 'protocol.dart';

/// Ce que fait l'organisateur des requêtes reçues (base et règles).
abstract class HostHandler {
  /// Paquet courant de la campagne.
  Future<SyncBundle> bundle();

  /// Bande reçue d'un joueur ; renvoie les refus (vide si acceptée).
  Future<List<String>> receiveWarband(WarbandUpload upload);

  /// Partie déclarée par un joueur ; renvoie les refus (vide si enregistrée).
  Future<List<String>> declareGame(GameDeclaration declaration);
}

class CampaignServer {
  CampaignServer._(this._server, this.handler, this.code, this._clock) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final HostHandler handler;

  /// Code à 6 chiffres demandé aux joueurs.
  final String code;
  final DateTime Function() _clock;

  /// Essais de code faux par adresse : au-delà de [maxFailures], l'adresse
  /// est bloquée [lockout] (un code à 6 chiffres ne doit pas se deviner).
  static const maxFailures = 5;
  static const lockout = Duration(minutes: 1);
  final _failures = <String, ({int count, DateTime last})>{};

  /// Démarre le serveur sur toutes les interfaces IPv4, au port [port] si
  /// libre, sinon sur un port choisi par le système.
  static Future<CampaignServer> start(
    HostHandler handler, {
    required String code,
    int port = preferredPort,
    InternetAddress? address,
    DateTime Function()? clock,
  }) async {
    final bindTo = address ?? InternetAddress.anyIPv4;
    HttpServer server;
    try {
      server = await HttpServer.bind(bindTo, port);
    } on SocketException {
      server = await HttpServer.bind(bindTo, 0);
    }
    return CampaignServer._(server, handler, code, clock ?? DateTime.now);
  }

  int get port => _server.port;

  Future<void> stop() => _server.close(force: true);

  /// Adresses IPv4 de l'appareil sur le réseau local, à afficher pour une
  /// saisie à la main.
  static Future<List<String>> localAddresses() async => [
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
      for (final a in i.addresses)
        if (!a.isLoopback) a.address,
  ];

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      if (request.method == 'GET' && path == '$protocolPath/info') {
        final b = await handler.bundle();
        return await _json(
          response,
          HostInfo(campaignId: b.campaign.id, name: b.campaign.name, version: b.version).toJson(),
        );
      }
      if (!path.startsWith('$protocolPath/')) return await _status(response, HttpStatus.notFound);
      if (!_checkCode(request)) return;

      switch ((request.method, path)) {
        case ('GET', '$protocolPath/campagne'):
          final since = int.tryParse(request.uri.queryParameters['depuis'] ?? '');
          final b = await handler.bundle();
          if (since != null && b.version <= since) return await _status(response, HttpStatus.notModified);
          return await _json(response, b.toJson());
        case ('POST', '$protocolPath/bande'):
          final body = await _body(request);
          if (body == null) return;
          final errors = await handler.receiveWarband(WarbandUpload.fromJson(body));
          return await _reply(response, errors);
        case ('POST', '$protocolPath/partie'):
          final body = await _body(request);
          if (body == null) return;
          final errors = await handler.declareGame(GameDeclaration.fromJson(body));
          return await _reply(response, errors);
        default:
          return await _status(response, HttpStatus.notFound);
      }
    } catch (_) {
      // Corps illisible ou erreur de l'organisateur : la requête est refusée,
      // le serveur continue.
      return await _status(response, HttpStatus.badRequest);
    }
  }

  bool _checkCode(HttpRequest request) {
    final who = request.connectionInfo?.remoteAddress.address ?? '?';
    final now = _clock();
    final f = _failures[who];
    if (f != null && f.count >= maxFailures && now.difference(f.last) < lockout) {
      _status(request.response, HttpStatus.tooManyRequests);
      return false;
    }
    if (_sameCode(request.headers.value(codeHeader) ?? '', code)) {
      _failures.remove(who);
      return true;
    }
    final count = f == null || now.difference(f.last) >= lockout ? 1 : f.count + 1;
    _failures[who] = (count: count, last: now);
    _status(request.response, HttpStatus.forbidden);
    return false;
  }

  /// Comparaison en temps constant.
  static bool _sameCode(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<Map<String, Object?>?> _body(HttpRequest request) async {
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > maxBodyBytes) {
        await _status(request.response, HttpStatus.requestEntityTooLarge);
        return null;
      }
    }
    return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }

  Future<void> _reply(HttpResponse response, List<String> errors) async => _json(
    response,
    HostReply(errors: errors, bundle: errors.isEmpty ? await handler.bundle() : null).toJson(),
    status: errors.isEmpty ? HttpStatus.ok : HttpStatus.conflict,
  );

  Future<void> _json(HttpResponse response, Object json, {int status = HttpStatus.ok}) async {
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(json));
    await response.close();
  }

  Future<void> _status(HttpResponse response, int status) async {
    response.statusCode = status;
    await response.close();
  }
}
