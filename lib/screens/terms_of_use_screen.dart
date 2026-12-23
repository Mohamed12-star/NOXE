import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

/// "Conditions d'utilisation" — opened from the drawer.
///
/// Plain-language terms for a prediction (tips) app. Have them reviewed
/// by a legal professional before a commercial launch.
class TermsOfUseScreen extends StatelessWidget {
  const TermsOfUseScreen({super.key});

  static const String _lastUpdate = '23 décembre 2026';

  static const List<_Section> _sections = [
    _Section(
      '1. Qui peut utiliser N23 Pronos',
      "L'application est réservée aux personnes de 18 ans et plus. En l'utilisant, "
          "vous confirmez avoir l'âge légal et respecter les lois de votre pays.",
    ),
    _Section(
      '2. Un contenu informatif, sans garantie',
      "N23 Pronos publie des pronostics sportifs à titre purement informatif. "
          "Aucun pronostic n'est une garantie de gain : les résultats passés ne "
          "préjugent pas des résultats futurs. Vous restez seul responsable de vos "
          "décisions.",
    ),
    _Section(
      '3. Pas de paris dans l\'application',
      "L'application ne permet pas de parier, ne reçoit ni ne gère aucune mise ni "
          "aucun gain, et ne contient aucun lien vers un site de paris. Certains "
          "pronostics peuvent être accompagnés d'un code de coupon d'un opérateur de "
          "paris, fourni à titre d'information et sans garantie. Vous restez seul "
          "responsable de votre pari.",
    ),
    _Section(
      '4. Votre compte',
      "Vous vous connectez avec votre compte Google. Vous êtes responsable de "
          "l'accès à votre compte. Vous pouvez le supprimer à tout moment depuis le "
          "menu (« Supprimer mon compte »).",
    ),
    _Section(
      '5. Abonnement VIP',
      "L'accès VIP s'achète dans l'application, par paiement via notre partenaire "
          "SasPay (Mobile Money ou carte). Il est lié à votre compte et valable pour la "
          "durée de la formule achetée. Les clés d'activation déjà délivrées restent "
          "valables ; elles ne peuvent être ni revendues ni partagées. Le remboursement "
          "d'un achat est régi par les conditions de la plateforme de paiement.",
    ),
    _Section(
      '5 bis. Parrainage',
      "Chaque utilisateur reçoit un code de parrainage. Quand une personne saisit "
          "votre code avant son premier abonnement, vous gagnez 500 FCFA si elle prend "
          "la formule semaine, ou 1 000 FCFA pour la formule mois. La commission est "
          "versée une seule fois par filleul, à son premier abonnement payé.\n\n"
          "Vos gains s'accumulent dans votre portefeuille et peuvent être retirés vers "
          "un compte mobile money dès 2 000 FCFA. Chaque retrait est vérifié par notre "
          "équipe avant l'envoi. Vous êtes responsable du numéro indiqué : un envoi vers "
          "un mauvais numéro ne peut pas être récupéré.\n\n"
          "Il est interdit de se parrainer soi-même (par exemple avec un autre compte) "
          "ou de fausser le parrainage. En cas de fraude, nous pouvons refuser les "
          "retraits, annuler les gains concernés et suspendre le compte. Les montants "
          "et conditions du parrainage peuvent évoluer ; les gains déjà acquis restent "
          "dus.",
    ),
    _Section(
      '6. Ce qui est interdit',
      "• Copier, revendre ou republier les pronostics sans autorisation.\n"
          "• Tenter de contourner l'abonnement VIP ou de s'attribuer des accès.\n"
          "• Perturber le fonctionnement de l'application ou de ses serveurs.\n"
          "• Publier des contenus illégaux ou injurieux.",
    ),
    _Section(
      '7. Suspension',
      "Nous pouvons suspendre ou supprimer un compte ou une clé en cas d'abus, de "
          "fraude ou de non-respect de ces conditions.",
    ),
    _Section(
      '8. Limitation de responsabilité',
      "L'application est fournie « en l'état ». Nous ne pouvons pas être tenus "
          "responsables des pertes liées à l'usage des pronostics, ni des "
          "interruptions du service indépendantes de notre volonté.",
    ),
    _Section(
      '9. Jeu responsable',
      "Les paris comportent des risques : endettement, dépendance, isolement. Ne "
          "pariez que ce que vous pouvez vous permettre de perdre."
    ),
    _Section(
      '10. Modifications et contact',
      "Nous pouvons modifier ces conditions ; la date de mise à jour figure en haut "
          "de cette page. Pour toute question, écrivez à wendsdigitaloasis@gmail.com ou utilisez le Support depuis le menu de "
          "l'application.",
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
                    "CONDITIONS D'UTILISATION",
                    textAlign: TextAlign.center,
                    style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 8),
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
