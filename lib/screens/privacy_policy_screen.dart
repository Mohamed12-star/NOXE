import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

/// "Confidentialité" — the app's privacy policy.
///
/// Keep this text in sync with the policy URL given to Google Play and with
/// the Play Console "Data safety" form.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String _lastUpdate = '5 novembre 2026';

  static const List<_Section> _sections = [
    _Section(
      'Les données que nous collectons',
      "Vous vous connectez avec votre compte Google. Nous recevons alors de la part "
          "de Google : votre nom, votre adresse e-mail, votre photo de profil et un "
          "identifiant unique de compte. Nous ne recevons jamais votre mot de passe "
          "Google. La connexion est gérée par Firebase Authentication (Google).\n\n"
          "À votre première connexion, nous créons un profil (nom, e-mail, photo, "
          "formule gratuit/VIP, date de création) pour faire fonctionner l'application "
          "et gérer votre abonnement VIP.",
    ),
    _Section(
      'Ce que nous ne faisons pas',
      "• Nous ne vendons ni ne partageons vos données personnelles.\n"
          "• Nous n'utilisons aucun outil de suivi publicitaire ni de profilage.\n"
          "• Nous n'accédons ni à votre position, ni à vos contacts, ni à vos photos, "
          "ni à votre micro ou votre caméra.\n"
          "• Nous n'affichons aucune bannière publicitaire. Certains pronostics peuvent "
          "être accompagnés d'un code de coupon d'un opérateur de paris : c'est une "
          "simple information que vous pouvez copier.",
    ),
    _Section(
      'Ce qui est enregistré sur votre téléphone',
      "Votre choix de langue, ainsi que vos réponses et mentions « j'aime » "
          "sous les annonces, sont conservés uniquement sur votre appareil. Ils ne "
          "sont envoyés à aucun serveur et personne d'autre ne peut les voir. "
          "Désinstaller l'application les supprime.",
    ),
    _Section(
      'Données techniques',
      "Pour afficher les annonces, l'application se connecte aux serveurs Google "
          "Firebase. Comme pour tout service internet, votre adresse IP et des "
          "informations techniques (type d'appareil) sont alors visibles par ce "
          "prestataire, uniquement pour faire fonctionner et sécuriser le service. "
          "Nous ne les utilisons pas pour vous identifier.\n\n"
          "Notifications : si vous les autorisez, l'application utilise Firebase Cloud "
          "Messaging (Google) avec un identifiant technique de votre appareil pour "
          "vous envoyer nos annonces. Vous pouvez les désactiver à tout moment dans "
          "les réglages de votre téléphone.",
    ),
    _Section(
      'Abonnements VIP',
      "L'abonnement VIP se paie sur la page de paiement de notre partenaire "
          "Chariow (Mobile Money ou carte), pas dans l'application. À ce moment, "
          "Chariow collecte les informations que vous saisissez (par exemple votre "
          "e-mail et votre téléphone) selon sa propre politique de confidentialité, "
          "et nous les transmet pour traiter votre commande et vous assister. Nous "
          "ne recevons jamais vos données bancaires.\n\n"
          "Après le paiement, vous recevez une clé d'activation à saisir dans "
          "l'application. Elle est alors liée à votre compte (identifiant, e-mail, "
          "date d'activation et de fin) pour que votre abonnement vous suive sur "
          "tous vos téléphones. Une clé ne peut être activée que par un seul compte.",
    ),
    _Section(
      'Conservation et suppression de votre compte',
      "Nous conservons vos données tant que votre compte existe. Vous pouvez "
          "supprimer votre compte à tout moment depuis le menu « Supprimer mon "
          "compte » : votre profil et votre compte sont alors supprimés. Pour "
          "justifier un abonnement payé, l'enregistrement de la clé d'activation "
          "(sans votre nom) peut être conservé. Vous pouvez aussi nous écrire via le "
          "Support Telegram pour demander l'accès ou la suppression de vos données.",
    ),
    _Section(
      'Âge minimum et jeu responsable',
      "L'application est réservée aux personnes de 18 ans et plus.\n\n"
          "N23 Pronos publie des pronostics à titre purement informatif. "
          "L'application ne permet pas de parier, ne reçoit ni ne gère aucune mise "
          "ni aucun gain, et ne contient aucun lien vers un site de paris.\n\n"
          "Un pronostic n'est jamais une garantie de gain. Les paris comportent des "
          "risques : endettement, dépendance, isolement. Ne pariez que ce que vous "
          "pouvez vous permettre de perdre. Les paris sont interdits ou restreints "
          "dans certains pays : respectez la loi qui s'applique à vous."
    ),
    _Section(
      'Modifications et contact',
      "Nous pouvons modifier cette politique ; la date de mise à jour figure en "
          "haut de cette page. Pour toute question, écrivez-nous à wendsdigitaloasis@gmail.com ou via le Support "
          "Telegram depuis le menu « Aide / Support » de l'application.",
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(backIconFor(context), size: 18),
                  color: AppColors.textDark,
                ),
                Expanded(
                  child: Text(
                    tr('drawer_privacy').toUpperCase(),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.screenTitle,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Politique de confidentialité — N23 Pronos',
              style: AppTextStyles.leagueName.copyWith(fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              'Dernière mise à jour : $_lastUpdate',
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
            ),
            const SizedBox(height: 16),
            for (final section in _sections) ...[
              Text(
                section.title,
                style: AppTextStyles.categoryTitle.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                section.body,
                style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.textDark),
              ),
              const SizedBox(height: 18),
            ],
          ],
        ),
      ),
    );
  }
}

class _Section {
  final String title;
  final String body;
  const _Section(this.title, this.body);
}
