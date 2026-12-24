import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'affiliate_service.dart';
import 'api_client.dart';

/// Adresse publique de l'app web : le lien de parrainage y mène, sur iPhone
/// comme sur Android (la page propose ensuite de télécharger l'app Android).
const kAppWebUrl = 'https://n23-pronos.vercel.app';

/// Lien de parrainage d'un code : https://n23-pronos.vercel.app/?ref=ABC234
String referralLinkFor(String code) => '$kAppWebUrl/?ref=$code';

/// Code de parrainage valide (6 caractères, lettres et chiffres) ou null.
/// Même nettoyage que le serveur (server/lib/rules.js, normalizeReferralCode).
String? normalizeReferral(String? raw) {
  final code = (raw ?? '').toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  return code.length == 6 ? code : null;
}

/// Résultat de l'application automatique d'un lien de parrainage.
class ReferralOutcome {
  final bool applied;
  final String code;
  final String? message;
  const ReferralOutcome(this.applied, this.code, [this.message]);
}

/// Le lien de parrainage : le code lu dans l'adresse (?ref=) est gardé sur le
/// téléphone jusqu'à la connexion, puis appliqué au compte une seule fois.
class ReferralLink {
  ReferralLink._();

  static const _key = 'pending_referral_code';

  /// À l'ouverture de l'app web : garde le code du lien, s'il y en a un.
  static Future<void> captureFromUrl([Uri? url]) async {
    if (!kIsWeb && url == null) return;
    final code = normalizeReferral((url ?? Uri.base).queryParameters['ref']);
    if (code == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, code);
  }

  /// Code reçu par lien et pas encore appliqué.
  static Future<String?> pending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  /// Une fois connecté : applique le code reçu par lien. Le serveur refuse
  /// son propre code, un 2e parrain et un code saisi après un achat : le code
  /// est alors oublié. En cas de coupure réseau, il est gardé pour la
  /// prochaine ouverture. Renvoie null s'il n'y avait rien à faire.
  static Future<ReferralOutcome?> applyPending({Future<void> Function(String code)? apply}) async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == null) return null;
    try {
      await (apply ?? affiliateService.applyCode)(code);
      await prefs.remove(_key);
      return ReferralOutcome(true, code);
    } on ApiException catch (e) {
      // Refus définitifs seulement (code faux, propre code, déjà parrainé…).
      final definitive = e.status == 400 || e.status == 404 || e.status == 409;
      if (!definitive) return null;
      await prefs.remove(_key);
      // « Vous avez déjà un parrain » : rien à signaler.
      if (e.status == 409 && e.message.contains('déjà un parrain')) return null;
      return ReferralOutcome(false, code, e.message);
    } catch (_) {
      return null;
    }
  }
}
