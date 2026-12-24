import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Logos d'équipes et de championnats trouvés sur Wikipédia (API publique,
/// gratuite, sans clé). Couvre aussi les clubs africains, absents de
/// football-data.org. Renvoie '' quand rien n'est trouvé.
class WikipediaLogos {
  static final Map<String, String> _cache = {};

  /// [league] : true pour un championnat (recherche « football league »),
  /// false pour une équipe (recherche « football club »).
  static Future<String> find(String name, {bool league = false}) async {
    final query = name.trim();
    if (query.isEmpty) return '';
    final key = '${league ? 'L' : 'T'}:${query.toLowerCase()}';
    final cached = _cache[key];
    if (cached != null) return cached;

    final suffix = league ? 'football league' : 'football club';
    var url = '';
    // Wikipédia anglais d'abord (le plus complet pour les logos), puis français.
    for (final lang in const ['en', 'fr']) {
      url = await _search(lang, '$query $suffix', query);
      if (url.isNotEmpty) break;
    }
    if (url.isNotEmpty) _cache[key] = url;
    return url;
  }

  static const _stop = {'football', 'club', 'league', 'ligue', 'the', 'des', 'les', 'and', 'sports', 'sport'};

  static List<String> _words(String s) {
    const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
    const to = 'aaaaaaceeeeiiiinooooouuuuyy';
    final lower = s.toLowerCase().split('').map((c) {
      final i = from.indexOf(c);
      return i < 0 ? c : to[i];
    }).join();
    return lower.split(RegExp('[^a-z0-9]+')).where((w) => w.length >= 3).toList();
  }

  /// La page et l'image trouvées correspondent-elles vraiment au nom cherché ?
  /// (évite une photo de stade, ou le logo d'un autre championnat du même nom).
  static bool looksLikeLogo(String name, String title, String imageUrl) {
    final all = _words(name);
    final wanted = all.where((w) => !_stop.contains(w)).toList();
    final key = wanted.isEmpty ? all : wanted;
    final t = _words(title).join(' ');
    final hits = key.where(t.contains).length;
    if (key.isNotEmpty && hits * 2 < key.length) return false;
    final file = Uri.decodeComponent(imageUrl.split('/').last).toLowerCase();
    return RegExp(r'logo|crest|badge|emblem|escudo|ecusson|wappen|\.svg').hasMatch(file) ||
        key.any((w) => _words(file).join(' ').contains(w));
  }

  static Future<String> _search(String lang, String query, String name) async {
    final uri = Uri.https('$lang.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'format': 'json',
      'origin': '*', // autorise l'appel depuis la PWA (navigateur)
      'generator': 'search',
      'gsrsearch': query,
      'gsrlimit': '1',
      'prop': 'pageimages',
      'piprop': 'thumbnail',
      'pithumbsize': '250',
      'pilicense': 'any', // les écussons sont souvent des logos non libres
    });
    try {
      final res = await http
          .get(uri, headers: kIsWeb ? const {} : const {'User-Agent': 'N23Pronos/1.0 (https://n23-pronos.vercel.app)'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return '';
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final pages = (data['query'] as Map<String, dynamic>?)?['pages'] as Map<String, dynamic>?;
      if (pages == null || pages.isEmpty) return '';
      final page = pages.values.first as Map<String, dynamic>;
      // Lien propre, sans les paramètres de suivi.
      final source = ((page['thumbnail'] as Map<String, dynamic>?)?['source'] as String? ?? '').split('?').first;
      final title = (page['title'] as String?) ?? '';
      return source.isNotEmpty && looksLikeLogo(name, title, source) ? source : '';
    } catch (_) {
      return '';
    }
  }
}
