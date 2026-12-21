import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'football_data_api.dart';

/// Client for https://www.thesportsdb.com (API v1), used ONLY from the admin
/// screen to look up team badges by name (complement to football-data.org).
///
/// Works with the public free key "123" (limited, ~30 requests/minute). A
/// personal/premium key can be entered by the admin; it is stored on the
/// admin's own phone, never in the app code.
class TheSportsDbApi {
  static const _base = 'https://www.thesportsdb.com/api/v1/json';
  static const _prefKey = 'thesportsdb_api_key';
  static const defaultKey = '123';

  Future<String> getKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = prefs.getString(_prefKey) ?? '';
      return key.isEmpty ? defaultKey : key;
    } catch (_) {
      return defaultKey;
    }
  }

  Future<void> saveKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, key.trim());
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final key = await getKey();
    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('$_base/$key/$path'))
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const FootballApiException('Pas de connexion internet.');
    }
    if (response.statusCode == 429) {
      throw const FootballApiException('Trop de requêtes. Attendez une minute.');
    }
    if (response.statusCode != 200) {
      throw FootballApiException('Erreur du service (${response.statusCode}).');
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw const FootballApiException('Réponse illisible du service.');
    }
  }

  /// Teams whose name matches [name]. An empty list when nothing is found.
  Future<List<FootballTeam>> searchTeams(String name) async {
    final json = await _get('searchteams.php?t=${Uri.encodeQueryComponent(name.trim())}');
    return ((json['teams'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((t) => FootballTeam(
              (t['strTeam'] as String?) ?? '',
              ((t['strBadge'] ?? t['strTeamBadge']) as String?) ?? '',
              leagueId: (t['idLeague'] as String?) ?? '',
              leagueName: (t['strLeague'] as String?) ?? '',
            ))
        .where((t) => t.name.isNotEmpty)
        .toList();
  }

  /// Logo of a league, or '' when unknown.
  Future<String> leagueLogo(String leagueId) async {
    if (leagueId.isEmpty) return '';
    try {
      final json = await _get('lookupleague.php?id=$leagueId');
      final leagues = (json['leagues'] as List?) ?? const [];
      if (leagues.isEmpty || leagues.first is! Map) return '';
      final l = leagues.first as Map;
      return ((l['strBadge'] ?? l['strLogo']) as String?) ?? '';
    } catch (_) {
      return '';
    }
  }
}

final TheSportsDbApi theSportsDbApi = TheSportsDbApi();
