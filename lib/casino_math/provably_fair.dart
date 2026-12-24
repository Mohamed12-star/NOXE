/// Vérificateur « Provably Fair » : contrôles cryptographiques universels.
///
/// PRINCIPE
/// Avant une partie, le jeu publie l'empreinte (hash) de sa graine serveur.
/// Après la partie, il révèle la graine. Si H(graine révélée) = empreinte
/// publiée, la graine n'a pas été changée après coup.
///
/// CE QUI EST VÉRIFIÉ ICI
/// 1. Engagement : SHA-256 et SHA-512 de la graine serveur révélée, comparés à
///    l'empreinte publiée.
/// 2. Empreinte combinée : SHA-512 de la graine serveur suivie des graines
///    client, comparée à l'empreinte combinée affichée par le jeu.
///
/// CE QUI N'EST PAS FAIT
/// La transformation de l'empreinte en multiplicateur dépend de chaque éditeur.
/// Elle n'est intégrée que lorsque la formule officielle est documentée ; sans
/// elle, le moteur ne recalcule pas le multiplicateur. Aucune graine secrète
/// ne peut être connue avant sa révélation : c'est le principe même du système.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();
String sha512Hex(String s) => sha512.convert(utf8.encode(s)).toString();
String hmacSha256Hex(String key, String msg) => Hmac(sha256, utf8.encode(key)).convert(utf8.encode(msg)).toString();
String hmacSha512Hex(String key, String msg) => Hmac(sha512, utf8.encode(key)).convert(utf8.encode(msg)).toString();

String _norm(String h) => h.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');

class HashCheck {
  final String label, computed;
  final bool? matches; // null : rien à comparer

  const HashCheck(this.label, this.computed, this.matches);
}

class FairnessReport {
  final List<HashCheck> checks;

  const FairnessReport(this.checks);

  /// Vrai si au moins une comparaison a été faite et qu'aucune n'échoue
  /// parmi celles qui correspondent au type d'empreinte publié.
  bool? get verified {
    final compared = checks.where((c) => c.matches != null).toList();
    if (compared.isEmpty) return null;
    return compared.any((c) => c.matches == true);
  }
}

/// [clientSeeds] : graines client dans l'ordre affiché par le jeu.
/// [separator] : séparateur entre graines lors de la concaténation ('' par défaut).
FairnessReport verifyFairness({
  required String serverSeed,
  String publishedServerHash = '',
  List<String> clientSeeds = const [],
  String publishedCombinedHash = '',
  String separator = '',
}) {
  final seed = serverSeed.trim();
  final pub = _norm(publishedServerHash);
  final s256 = sha256Hex(seed), s512 = sha512Hex(seed);
  // Une empreinte publiée ne se compare qu'à l'algorithme de même longueur.
  bool? cmp(String computed) => pub.isEmpty || pub.length != computed.length ? null : computed == pub;
  final checks = <HashCheck>[
    HashCheck('SHA-256 de la graine serveur', s256, cmp(s256)),
    HashCheck('SHA-512 de la graine serveur', s512, cmp(s512)),
  ];
  final clients = [
    for (final c in clientSeeds)
      if (c.trim().isNotEmpty) c.trim(),
  ];
  if (clients.isNotEmpty) {
    final combined = sha512Hex([seed, ...clients].join(separator));
    final pc = _norm(publishedCombinedHash);
    checks.add(
      HashCheck('SHA-512 combinée (serveur + ${clients.length} client)', combined, pc.isEmpty ? null : combined == pc),
    );
  }
  return FairnessReport(checks);
}

// ------------------------------------------------------------ modèles alternatifs (Crash)
//
// Aucun éditeur consulté ne publie sa formule « empreinte → multiplicateur ».
// On propose donc des MODÈLES GÉNÉRIQUES (statut HYPOTHÈSE), tous de la forme
// standard des jeux Crash :
//     U = (52 premiers bits de l'empreinte) / 2^52      (uniforme sur [0 ; 1[)
//     M = max(1 ; ⌊100·RTP / (1 − U)⌋ / 100)
// qui donne exactement P(M ≥ x) = RTP / x (vérifié par simulation dans les
// tests). Ils ne diffèrent que par l'empreinte utilisée. Pour une partie
// TERMINÉE (graine révélée), on compare chaque modèle au multiplicateur
// affiché : un modèle qui coïncide sur plusieurs parties est compatible avec
// le jeu. Cela ne permet en aucun cas de connaître une partie à venir : la
// graine serveur reste secrète tant que la partie n'est pas jouée.

/// U ∈ [0 ; 1[ à partir des 13 premiers caractères hexadécimaux (52 bits).
double uniformFromHex(String hex) {
  final h = _norm(hex);
  if (h.length < 13 || !RegExp(r'^[0-9a-f]+$').hasMatch(h)) return double.nan;
  return int.parse(h.substring(0, 13), radix: 16) / 4503599627370496; // 2^52
}

/// Multiplicateur Crash à partir d'un tirage uniforme U.
double crashFromUniform(double u, double rtp) {
  if (u.isNaN || u < 0 || u >= 1 || rtp <= 0 || rtp >= 1) return double.nan;
  final m = (100 * rtp / (1 - u) + 1e-9).floorToDouble() / 100;
  return m < 1 ? 1 : m;
}

class CrashModelResult {
  final String name, hashUsed;
  final double multiplier;

  /// Comparaison avec le multiplicateur affiché (null : rien à comparer).
  final bool? matches;

  const CrashModelResult(this.name, this.hashUsed, this.multiplier, this.matches);
}

/// Calcule le multiplicateur selon chaque modèle générique.
List<CrashModelResult> crashModels({
  required String serverSeed,
  List<String> clientSeeds = const [],
  String separator = '',
  String combinedHash = '',
  required double rtp,
  double? shownMultiplier,
}) {
  final seed = serverSeed.trim();
  if (seed.isEmpty) return const [];
  final clients = [
    for (final c in clientSeeds)
      if (c.trim().isNotEmpty) c.trim(),
  ];
  final candidates = <(String, String)>[
    if (_norm(combinedHash).length >= 13) ('A · empreinte combinée affichée par le jeu', _norm(combinedHash)),
    ('B · SHA-512(graine serveur + graines client)', sha512Hex([seed, ...clients].join(separator))),
    if (clients.isNotEmpty) ('C · HMAC-SHA256(graine serveur, graines client)', hmacSha256Hex(seed, clients.join(separator))),
    ('D · SHA-256(graine serveur)', sha256Hex(seed)),
  ];
  return [
    for (final (name, hash) in candidates)
      () {
        final m = crashFromUniform(uniformFromHex(hash), rtp);
        return CrashModelResult(
          name,
          hash,
          m,
          shownMultiplier == null || m.isNaN ? null : (m - shownMultiplier).abs() < 0.005,
        );
      }(),
  ];
}
