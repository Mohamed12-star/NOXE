import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/casino_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/casino_analysis_view.dart';
import '../widgets/category_art.dart';
import '../widgets/push_once.dart';

const _responsible =
    'Les jeux de casino reposent sur le hasard : aucun gain n\'est garanti. '
    'Jouez de façon responsable, uniquement avec ce que vous pouvez perdre. Réservé aux 18 ans et plus.';

// ------------------------------------------------------------ bookmakers

/// Liste des bookmakers ; un toucher ouvre ses jeux.
class CasinoScreen extends StatelessWidget {
  const CasinoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.casino_outlined, color: Color(0xFF4A90E2)),
            SizedBox(width: 8),
            Text('CASINO', style: TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700)),
          ],
        ),
        centerTitle: true,
      ),
      body: StreamBuilder<List<CasinoBookmaker>>(
        stream: casinoRepository.bookmakers(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snapshot.data!;
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Les casinos arrivent bientôt.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textGrey),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const N23CodeNotice(),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.6,
                children: [
                  for (final b in list)
                    _BookmakerTile(
                      bookmaker: b,
                      onTap: () =>
                          pushOnce(context, MaterialPageRoute(builder: (_) => CasinoGamesScreen(bookmaker: b))),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const _ResponsibleNote(),
            ],
          );
        },
      ),
    );
  }
}

class _BookmakerTile extends StatelessWidget {
  final CasinoBookmaker bookmaker;
  final VoidCallback onTap;

  const _BookmakerTile({required this.bookmaker, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = BookmakerMark(bookmaker.name);
    return Material(
      color: bookmaker.background,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        child: bookmaker.logo.isEmpty
            ? name
            : Padding(
                padding: const EdgeInsets.all(6),
                child: _NetImage(bookmaker.logo, fit: BoxFit.contain, fallback: name),
              ),
      ),
    );
  }
}

// ------------------------------------------------------------ jeux d'un bookmaker

class CasinoGamesScreen extends StatelessWidget {
  final CasinoBookmaker bookmaker;

  const CasinoGamesScreen({super.key, required this.bookmaker});

  @override
  Widget build(BuildContext context) {
    final b = bookmaker;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: b.background, borderRadius: BorderRadius.circular(9)),
              child: b.logo.isEmpty
                  ? const Icon(Icons.casino_rounded, color: Colors.white, size: 20)
                  : _NetImage(b.logo, fit: BoxFit.contain),
            ),
            const SizedBox(width: 10),
            const Text('PREDICTORS', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .5)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          N23CodeNotice(bookmaker: b),
          const SizedBox(height: 14),
          if (b.promoCode.isNotEmpty || b.link.isNotEmpty) ...[_PromoBanner(bookmaker: b), const SizedBox(height: 14)],
          if (b.games.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Aucun jeu pour le moment.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textGrey),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.72,
              children: [
                for (final g in b.games)
                  _GameTile(
                    game: g,
                    onTap: () => pushOnce(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CasinoGameScreen(bookmaker: b, game: g),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 24),
          const _ResponsibleNote(),
        ],
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  final CasinoGame game;
  final VoidCallback onTap;

  const _GameTile({required this.game, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final placeholder = GameArt(game.name);
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      elevation: 1.5,
      child: InkWell(
        onTap: onTap,
        child: game.image.isEmpty ? placeholder : _NetImage(game.image, fit: BoxFit.cover, fallback: placeholder),
      ),
    );
  }
}

// ------------------------------------------------------------ page d'un jeu

class CasinoGameScreen extends StatelessWidget {
  final CasinoBookmaker bookmaker;
  final CasinoGame game;

  const CasinoGameScreen({super.key, required this.bookmaker, required this.game});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        title: Text(game.name, style: AppTextStyles.leagueName.copyWith(fontSize: 17)),
      ),
      body: Center(
        child: ConstrainedBox(
          // Téléphone, tablette et ordinateur : colonne lisible et centrée.
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Center(
                child: SizedBox(
                  width: 150,
                  height: 208,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: _GameTile(game: game, onTap: () {}),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              N23CodeNotice(bookmaker: bookmaker),
              const SizedBox(height: 14),
              CasinoAnalysisPanel(bookmaker: bookmaker, game: game),
              const SizedBox(height: 14),
              if (bookmaker.promoCode.isNotEmpty || bookmaker.link.isNotEmpty || game.link.isNotEmpty)
                _PromoBanner(bookmaker: bookmaker, gameLink: game.link),
              const SizedBox(height: 20),
              const _ResponsibleNote(),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ éléments communs

class _PromoBanner extends StatelessWidget {
  final CasinoBookmaker bookmaker;
  final String gameLink;

  const _PromoBanner({required this.bookmaker, this.gameLink = ''});

  @override
  Widget build(BuildContext context) {
    final link = gameLink.isNotEmpty ? gameLink : bookmaker.link;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD8A8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bookmaker.promoCode.isNotEmpty)
            Row(
              children: [
                const Icon(Icons.card_giftcard_rounded, color: Color(0xFFE8590C)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: 'Code promo ${bookmaker.name} : '),
                        TextSpan(
                          text: bookmaker.promoCode,
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: bookmaker.promoCode));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copié !')));
                  },
                  child: const Text('Copier'),
                ),
              ],
            ),
          if (link.isNotEmpty) ...[
            if (bookmaker.promoCode.isNotEmpty) const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text('Jouer sur ${bookmaker.name}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE8590C),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Condition d'accès : les pronostics Casino N23 sont réservés aux comptes
/// créés chez le bookmaker avec le code promo N23.
class N23CodeNotice extends StatelessWidget {
  final CasinoBookmaker? bookmaker;

  const N23CodeNotice({super.key, this.bookmaker});

  @override
  Widget build(BuildContext context) {
    final b = bookmaker;
    final code = (b == null || b.promoCode.isEmpty) ? 'N23' : b.promoCode;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95)]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFB066), size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(color: Colors.white, height: 1.4, fontSize: 13.5),
                children: [
                  const TextSpan(
                    text: 'Pronostics Casino N23 : uniquement pour nos abonnés. Ça passe seulement avec un compte ',
                  ),
                  TextSpan(
                    text: b == null ? 'bookmaker' : b.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const TextSpan(text: ' créé avec le code promo '),
                  TextSpan(
                    text: code,
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFB066)),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          ),
          if (code.isNotEmpty)
            IconButton(
              tooltip: 'Copier le code',
              icon: const Icon(Icons.copy_rounded, color: Colors.white, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Code $code copié !')));
              },
            ),
        ],
      ),
    );
  }
}

class _ResponsibleNote extends StatelessWidget {
  const _ResponsibleNote();

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 16, color: AppColors.textGrey),
        SizedBox(width: 6),
        Expanded(
          child: Text(_responsible, style: TextStyle(fontSize: 11.5, color: AppColors.textGrey, height: 1.35)),
        ),
      ],
    );
  }
}

/// Image réseau qui remplit sa case (affichée par le navigateur dans la PWA).
class _NetImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final Widget? fallback;

  const _NetImage(this.url, {required this.fit, this.fallback});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      webHtmlElementStrategy: kIsWeb ? WebHtmlElementStrategy.fallback : WebHtmlElementStrategy.never,
      errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
    );
  }
}
