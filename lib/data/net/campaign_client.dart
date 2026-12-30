// Client d'un joueur d'une campagne partagée (lot D, SPEC §6.4). Protocole
// dans `protocol.dart`. Chaque erreur devient une [CampaignNetError] avec un
// message en français, à afficher tel quel.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/models/campaign/shared_campaign.dart';
import 'protocol.dart';

class CampaignNetError implements Exception {
  const CampaignNetError(this.message);
  final String message;

  @override
  String toString() => message;
}

class CampaignClient {
  /// [address] : `hôte:port` (ou `hôte`, port [preferredPort]).
  CampaignClient(String address, this.code, {HttpClient? client, this.timeout = const Duration(seconds: 8)})
    : base = parseAddress(address),
      _http = client ?? HttpClient();

  final Uri base;
  final String code;
  final Duration timeout;
  final HttpClient _http;

  /// Lit `hôte:port` saisi à la main. Lève [CampaignNetError] s'il est illisible.
  static Uri parseAddress(String address) {
    final text = address.trim();
    final uri = Uri.tryParse(text.contains('://') ? text : 'http://$text');
    if (uri == null || uri.host.isEmpty) throw const CampaignNetError('Adresse illisible : saisissez hôte:port.');
    return uri.replace(scheme: 'http', port: uri.hasPort ? uri.port : preferredPort, path: '');
  }

  void close() => _http.close(force: true);

  /// Nom et version de la campagne (sans code).
  Future<HostInfo> info() async {
    final (status, json) = await _send('GET', '/info');
    _expectOk(status);
    return HostInfo.fromJson(json!);
  }

  /// Paquet de la campagne, ou `null` si l'organisateur n'a rien de plus
  /// récent que la version [since].
  Future<SyncBundle?> fetch({int? since}) async {
    final (status, json) = await _send('GET', '/campagne', query: {if (since != null) 'depuis': '$since'});
    if (status == HttpStatus.notModified) return null;
    _expectOk(status);
    return SyncBundle.fromJson(json!);
  }

  /// Envoie sa bande ; renvoie la réponse de l'organisateur (refus ou paquet).
  Future<HostReply> sendWarband(WarbandUpload upload) => _post('/bande', upload.toJson());

  /// Déclare une partie ; renvoie la réponse de l'organisateur.
  Future<HostReply> declareGame(GameDeclaration declaration) => _post('/partie', declaration.toJson());

  Future<HostReply> _post(String path, Map<String, Object?> body) async {
    final (status, json) = await _send('POST', path, body: body);
    if (status != HttpStatus.conflict) _expectOk(status);
    return HostReply.fromJson(json!);
  }

  void _expectOk(int status) {
    switch (status) {
      case HttpStatus.ok:
        return;
      case HttpStatus.forbidden:
        throw const CampaignNetError('Code de campagne refusé.');
      case HttpStatus.tooManyRequests:
        throw const CampaignNetError('Trop de codes faux : réessayez dans une minute.');
      default:
        throw CampaignNetError('L\'organisateur a refusé la demande (erreur $status).');
    }
  }

  Future<(int, Map<String, Object?>?)> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final uri = base.replace(
      path: '$protocolPath$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    try {
      final request = await _http.openUrl(method, uri).timeout(timeout);
      request.headers.set(codeHeader, code);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      return (response.statusCode, text.isEmpty ? null : jsonDecode(text) as Map<String, Object?>);
    } on TimeoutException {
      throw const CampaignNetError('L\'organisateur ne répond pas : vérifiez qu\'il est sur le même réseau.');
    } on SocketException {
      throw const CampaignNetError('Organisateur introuvable : vérifiez l\'adresse et le réseau.');
    } on HttpException {
      throw const CampaignNetError('La connexion à l\'organisateur a été coupée.');
    } on FormatException {
      throw const CampaignNetError('Réponse illisible de l\'organisateur.');
    }
  }
}
