import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class FootballTeam {
  final String name;
  final String crest;
  /// Set for teams found on TheSportsDB (used to fetch the league logo).
  final String leagueId;
  final String leagueName;
  const FootballTeam(this.name, this.crest, {this.leagueId = '', this.leagueName = ''});
}

class FootballCompetition {
  final String code;
  final String name;
  final String emblem;
  final List<FootballTeam> teams;
  const FootballCompetition(this.code, this.name, this.emblem, this.teams);
}

class FootballApiException implements Exception {
  final String message;
  const FootballApiException(this.message);
  @override
  String toString() => message;
}

/// Client for https://www.football-data.org (API v4), used ONLY from the
/// admin screen to look up team crests and competition emblems.
///
/// The API key is entered by the admin and stored on the admin's own phone
/// (SharedPreferences) — it is never written in the app code, so it isn't
/// shipped to users inside the APK.
class FootballDataApi {
  static const _base = 'https://api.football-data.org/v4';
  static const _prefKey = 'football_data_api_key';

  /// Competitions available on the free plan (code, display name).
  static const freeCompetitions = <(String, String)>[
    ('PL', 'Premier League'),
    ('ELC', 'Championship'),
    ('PD', 'Primera Division'),
    ('SA', 'Serie A'),
    ('BL1', 'Bundesliga'),
    ('FL1', 'Ligue 1'),
    ('DED', 'Eredivisie'),
    ('PPL', 'Primeira Liga'),
    ('BSA', 'Campeonato Brasileiro Série A'),
    ('CL', 'UEFA Champions League'),
    ('EC', 'European Championship'),
    ('WC', 'FIFA World Cup'),
  ];

  // Free plan = 10 calls/minute: keep results so each competition is only
  // fetched once per session.
  final Map<String, FootballCompetition> _cache = {};

  Future<String> getKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_prefKey) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> saveKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, key.trim());
    _cache.clear();
  }

  Future<FootballCompetition> loadCompetition(String code) async {
    final cached = _cache[code];
    if (cached != null) return cached;

    final key = await getKey();
    if (key.isEmpty) {
      throw const FootballApiException(
        "Ajoutez d'abord votre clé API football-data.org (icône clé).",
      );
    }

    final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('$_base/competitions/$code/teams'),
            headers: {'X-Auth-Token': key},
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const FootballApiException('Pas de connexion internet.');
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 400:
      case 401:
        throw const FootballApiException('Clé API invalide.');
      case 403:
        throw const FootballApiException(
          "Cette compétition n'est pas incluse dans votre abonnement.",
        );
      case 429:
        throw const FootballApiException(
          'Trop de requêtes (10 par minute). Attendez une minute.',
        );
      default:
        throw FootballApiException('Erreur du service (${response.statusCode}).');
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final competition = (json['competition'] as Map<String, dynamic>?) ?? {};
    final teams = ((json['teams'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((t) => FootballTeam(
              (t['shortName'] as String?)?.isNotEmpty == true
                  ? t['shortName'] as String
                  : (t['name'] as String? ?? ''),
              (t['crest'] as String?) ?? '',
            ))
        .where((t) => t.name.isNotEmpty)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final result = FootballCompetition(
      code,
      (competition['name'] as String?) ?? code,
      (competition['emblem'] as String?) ?? '',
      teams,
    );
    _cache[code] = result;
    return result;
  }
}

final FootballDataApi footballDataApi = FootballDataApi();
