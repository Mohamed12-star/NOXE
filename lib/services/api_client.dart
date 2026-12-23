import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Adresse du serveur N23 déployé sur Vercel (sans / final).
/// À remplacer par l'adresse donnée par Vercel après le déploiement.
const String kServerUrl = 'https://n23-server.vercel.app';

/// Erreur renvoyée par le serveur, avec un message prêt à afficher.
class ApiException implements Exception {
  final String message;
  final int status;
  const ApiException(this.message, [this.status = 0]);

  @override
  String toString() => message;
}

/// Appelle une route du serveur N23 avec le jeton de l'utilisateur connecté.
/// Le serveur détient la clé SasPay : elle n'est jamais dans l'application.
Future<Map<String, dynamic>> callServer(String path, [Map<String, dynamic> body = const {}]) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const ApiException('Connectez-vous pour continuer.', 401);

  final String? token;
  try {
    token = await user.getIdToken();
  } catch (_) {
    throw const ApiException('Pas de connexion internet. Réessayez.');
  }

  final http.Response response;
  try {
    response = await http
        .post(
          Uri.parse('$kServerUrl$path'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
  } on TimeoutException {
    throw const ApiException('Le serveur ne répond pas. Réessayez.');
  } catch (_) {
    throw const ApiException('Pas de connexion internet. Réessayez.');
  }

  Map<String, dynamic> data = const {};
  try {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) data = decoded;
  } catch (_) {}

  if (response.statusCode >= 400) {
    throw ApiException(
      (data['error'] as String?) ?? 'Erreur du serveur. Réessayez plus tard.',
      response.statusCode,
    );
  }
  return data;
}
