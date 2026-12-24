/// Fiches techniques centralisées des jeux du Casino N23.
///
/// RÈGLE : un RTP ou un multiplicateur maximal n'est renseigné que s'il a été
/// lu sur la page OFFICIELLE de l'éditeur ; il est alors accompagné de sa
/// source et de sa date de vérification. Sinon il vaut null et l'interface
/// affiche « Non vérifié ».
///
/// Une valeur d'éditeur décrit la version de référence du jeu. Un bookmaker
/// peut distribuer une version à RTP différent : la valeur de la plateforme
/// reste « non vérifiée » tant que l'admin ne l'a pas relevée dans le jeu
/// (fiche « Règles » du jeu chez ce bookmaker).
library;

enum GameMechanic { crash, rowGrid, mines, dice, coinflip, colors, thimbles, custom, none }

class GameSheet {
  final String slug, name;

  /// Éditeur et origine de l'information (null : non vérifié).
  final String? publisher, publisherSource;
  final GameMechanic mechanic;

  /// Le mécanisme est-il établi (true) ou déduit du nom / du visuel (false) ?
  final bool mechanicConfirmed;

  final double? rtp;
  final double? maxMultiplier;

  /// URL officielle et date de vérification des valeurs ci-dessus.
  final String? source;
  final String? checkedOn;

  final String rules;

  /// Paramètres officiels de la grille (Mines), s'ils sont documentés.
  final List<int> officialGridSides;

  /// Multiplicateurs officiels publiés par l'éditeur (sans leurs probabilités).
  final List<double> officialMultipliers;

  /// Remarque de vérification (ex. contradiction entre sources).
  final String? note;

  /// Valeurs relevées sur des sites tiers (avis, agrégateurs), PAS chez
  /// l'éditeur : utilisées avec le statut ESTIMÉE, jamais OFFICIELLE.
  final double? estimatedRtp;
  final double? estimatedMax;
  final String? estimateSource;

  const GameSheet({
    required this.slug,
    required this.name,
    required this.mechanic,
    this.mechanicConfirmed = false,
    this.publisher,
    this.publisherSource,
    this.rtp,
    this.maxMultiplier,
    this.source,
    this.checkedOn,
    this.rules = '',
    this.officialGridSides = const [],
    this.officialMultipliers = const [],
    this.note,
    this.estimatedRtp,
    this.estimatedMax,
    this.estimateSource,
  });

  bool get rtpVerified => rtp != null && source != null;
  bool get maxVerified => maxMultiplier != null && source != null;
  double? get houseEdge => rtp == null ? null : 1 - rtp!;

  /// Liste des informations encore non vérifiées.
  List<String> get unverified => [
    if (publisher == null) 'Éditeur',
    if (!mechanicConfirmed) 'Mécanique (déduite du nom)',
    if (!rtpVerified) 'RTP',
    if (mechanic == GameMechanic.crash && !maxVerified) 'Multiplicateur maximal',
    if (mechanic == GameMechanic.rowGrid) 'Règles de la grille',
    if (mechanic == GameMechanic.colors) 'Composition de la roue',
    if (mechanic == GameMechanic.custom) 'Probabilité de chaque pari',
  ];

  /// Formule applicable à la mécanique.
  String get formula => switch (mechanic) {
    GameMechanic.crash => 'P(M ≥ x) = RTP / x ; E = RTP − 1 pour toute cible ; σ = √(RTP·(x − RTP))',
    GameMechanic.rowGrid => 'P(rangée k) = Π (1 − perdantes/cases) ; E = P(k)·M(k) − 1',
    GameMechanic.mines => 'P(k) = C(N − m, k) / C(N, k) ; M(k) = RTP / P(k) ; E = RTP − 1',
    GameMechanic.dice => 'P(sous T) = T / 100 ; M = RTP / P ; E = RTP − 1',
    GameMechanic.coinflip => 'P = (1/2)^k pour k lancers ; M = RTP / P ; E = RTP − 1',
    GameMechanic.colors => 'P(couleur) = cases / total ; E = P·M − 1 (RTP calculé par couleur)',
    GameMechanic.thimbles => 'P = 1 / n gobelets ; M = RTP·n ; E = RTP − 1',
    GameMechanic.custom => 'Pour chaque pari : E = P·M − 1 ; RTP du pari = P·M (P et M relevés dans le jeu)',
    GameMechanic.none => 'Aucune formule : règles non documentées',
  };
}

const _checked = '24/12/2026';
const _mines1winSource =
    'RTP : site miroir non officiel de 1win ; maximum ×4000 : slotcatalog.com (RTP « N/A »), 24/12/2026';
const _onArtwork = 'Nom de l\'éditeur imprimé sur la vignette du jeu';

const _crashRules =
    'Un multiplicateur monte à partir de ×1,00 et s\'arrête au hasard. Le joueur encaisse '
    'avant l\'arrêt (manuellement ou par retrait automatique) ; sinon la mise est perdue.';
const _minesRules =
    'Une grille de N cases cache m mines. Le joueur découvre des cases une à une et peut '
    'encaisser à tout moment ; une mine fait perdre la mise.';
const _gridRules =
    'Des rangées de cases, dont certaines perdantes. On monte rangée par rangée et on encaisse '
    'quand on veut ; une case perdante fait perdre la mise.';

GameSheet _crash(
  String slug,
  String name, {
  String? publisher,
  String? publisherSource,
  bool confirmed = true,
  double? estimatedRtp,
  double? estimatedMax,
  String? estimateSource,
  String? note,
}) => GameSheet(
  slug: slug,
  name: name,
  mechanic: GameMechanic.crash,
  mechanicConfirmed: confirmed,
  publisher: publisher,
  publisherSource: publisherSource,
  rules: _crashRules,
  estimatedRtp: estimatedRtp,
  estimatedMax: estimatedMax,
  estimateSource: estimateSource,
  note: note,
);

GameSheet _mines(
  String slug,
  String name, {
  String? publisher,
  String? publisherSource,
  double? estimatedRtp,
  double? estimatedMax,
  String? estimateSource,
}) => GameSheet(
  slug: slug,
  name: name,
  mechanic: GameMechanic.mines,
  mechanicConfirmed: true,
  publisher: publisher,
  publisherSource: publisherSource,
  rules: _minesRules,
  estimatedRtp: estimatedRtp,
  estimatedMax: estimatedMax,
  estimateSource: estimateSource,
);

/// Catalogue par identifiant (assetSlug du nom du jeu).
final Map<String, GameSheet> gameCatalog = {
  for (final s in <GameSheet>[
    // ----- Crash
    _crash(
      'aviator',
      'Aviator',
      publisher: 'Spribe',
      publisherSource: 'Logo officiel du jeu',
      estimatedRtp: 0.97,
      estimateSource: 'Sites d\'avis (tuttosport.com, sigma.world), 24/12/2026',
      note: 'Un blog affirme que l\'opérateur peut régler le RTP à 94, 96 ou 97 % : à vérifier dans le jeu.',
    ),
    _crash(
      'aviatrix',
      'Aviatrix',
      publisher: 'Aviatrix',
      publisherSource: 'aviatrix.bet (RTP non indiqué)',
      estimatedRtp: 0.97,
      estimatedMax: 10000,
      estimateSource: 'Sites d\'avis (vegasslotsonline.com, pokerlistings.com), 24/12/2026 ; lcb.org : RTP non publié',
    ),
    _crash(
      'jetx',
      'JetX',
      publisher: 'SmartSoft Gaming',
      publisherSource: 'smartsoftgaming.com/games/jetx (RTP non indiqué)',
      estimatedRtp: 0.97,
      estimatedMax: 25000,
      estimateSource: 'Sites d\'avis (sigma.world, slotcatalog.com), 24/12/2026 ; pokerlistings.com donne ×10 000',
    ),
    _crash(
      'luckyjet',
      'Lucky Jet',
      publisher: '1win Games',
      publisherSource: _onArtwork,
      estimatedRtp: 0.97,
      estimatedMax: 5072,
      estimateSource: 'slotcatalog.com, 24/12/2026',
    ),
    const GameSheet(
      slug: 'spaceman',
      name: 'Spaceman',
      mechanic: GameMechanic.crash,
      mechanicConfirmed: true,
      publisher: 'Pragmatic Play',
      publisherSource: 'pragmaticplay.com',
      rtp: 0.95,
      source: 'https://www.pragmaticplay.com/en/games/spaceman/',
      checkedOn: _checked,
      rules: _crashRules,
      note:
          'Plusieurs sites d\'avis indiquent 96,5 % : la page officielle indique 95 %. Multiplicateur maximal '
          'non indiqué sur la page officielle.',
    ),
    const GameSheet(
      slug: 'crashx',
      name: 'Crash X',
      mechanic: GameMechanic.crash,
      mechanicConfirmed: true,
      publisher: 'Turbo Games',
      publisherSource: 'turbogames.io',
      rtp: 0.96,
      maxMultiplier: 999999,
      source: 'https://turbogames.io/games/crash-x/',
      checkedOn: _checked,
      rules:
          '$_crashRules Résultat fixé par une graine cryptographique avant la partie, vérifiable ensuite '
          '(Provably Fair, selon l\'éditeur).',
      note:
          'Identification du jeu de N23 avec le Crash X de Turbo Games d\'après le nom et le visuel : à confirmer '
          'dans la fiche « Règles » du jeu chez chaque bookmaker.',
    ),
    _crash('crash', 'Crash'),
    _crash('crash1917', 'Crash 1917', confirmed: false),
    _crash('crasher', 'Crasher', confirmed: false),
    _crash('crashroyale', 'Crash Royale', confirmed: false),
    _crash('dragonscrash', 'Dragon\'s Crash', confirmed: false),
    _crash('rocketon', 'Rocketon', confirmed: false),
    _crash('topeagle', 'Top Eagle', confirmed: false),
    _crash('aero', 'Aero', confirmed: false),
    _crash('footballx', 'Football X', confirmed: false),
    _crash('maestro', 'Maestro', confirmed: false),
    _crash('spacexy', 'SpaceXY', confirmed: false),
    // ----- Grilles par rangées
    const GameSheet(
      slug: 'appleoffortune',
      name: 'Apple of Fortune',
      mechanic: GameMechanic.rowGrid,
      mechanicConfirmed: true,
      rules: _gridRules,
    ),
    const GameSheet(
      slug: 'towers',
      name: 'Towers',
      mechanic: GameMechanic.rowGrid,
      mechanicConfirmed: true,
      publisher: 'Turbo Games',
      publisherSource: 'turbogames.io',
      rtp: 0.95,
      maxMultiplier: 3840.21,
      source: 'https://turbogames.io/games/towers/',
      checkedOn: _checked,
      rules:
          '$_gridRules Cinq niveaux de difficulté : le joueur choisit combien de croix rouges se cachent '
          'dans chaque ligne (selon l\'éditeur).',
      note: 'Nombre de cases par ligne pour chaque niveau non indiqué sur la page officielle : à relever dans le jeu.',
    ),
    // ----- Mines
    const GameSheet(
      slug: 'turbomines',
      name: 'Turbo Mines',
      mechanic: GameMechanic.mines,
      mechanicConfirmed: true,
      publisher: 'Turbo Games',
      publisherSource: 'turbogames.io',
      rtp: 0.95,
      maxMultiplier: 805001,
      source: 'https://turbogames.io/games/turbomines/',
      checkedOn: _checked,
      rules: '$_minesRules Grilles 3×3, 5×5, 7×7 ou 9×9 ; mode Turbo ; Provably Fair (selon l\'éditeur).',
      officialGridSides: [3, 5, 7, 9],
    ),
    _mines(
      'mines',
      'Mines',
      publisher: '1win Games',
      publisherSource: _onArtwork,
      estimatedRtp: 0.97,
      estimatedMax: 4000,
      estimateSource: _mines1winSource,
    ),
    _mines(
      'mines2',
      'Mines',
      publisher: '1win Games',
      publisherSource: _onArtwork,
      estimatedRtp: 0.97,
      estimatedMax: 4000,
      estimateSource: _mines1winSource,
    ),
    _mines('minesblast', 'Mines Blast', publisher: 'Mascot Gaming', publisherSource: _onArtwork),
    _mines('footballmines', 'Football Mines', publisher: 'Funky Games', publisherSource: _onArtwork),
    _mines('gemsmines', 'Gems Mines'),
    _mines('minesbb', 'Mines BB', publisher: 'Barbara Bang', publisherSource: _onArtwork),
    _mines('minesplus', 'Mines Plus'),
    _mines('mimines', 'Mines'),
    // ----- Tirage unique
    const GameSheet(
      slug: 'dice',
      name: 'Dice',
      mechanic: GameMechanic.dice,
      mechanicConfirmed: true,
      publisher: '1win Games',
      publisherSource: _onArtwork,
      rules:
          'Un nombre est tiré uniformément entre 0 et 100. Le joueur choisit un seuil et gagne si le '
          'tirage est en dessous (ou au-dessus).',
    ),
    const GameSheet(
      slug: 'magicdice',
      name: 'Magic Dice',
      mechanic: GameMechanic.dice,
      rules: 'Jeu de dés : règles exactes à relever dans le jeu (le moteur suppose un tirage uniforme sur 100).',
    ),
    const GameSheet(
      slug: 'coinflip',
      name: 'Coinflip',
      mechanic: GameMechanic.coinflip,
      mechanicConfirmed: true,
      publisher: '1win Games',
      publisherSource: _onArtwork,
      rules: 'Pile ou face, deux issues équiprobables ; certaines versions permettent d\'enchaîner les lancers.',
    ),
    const GameSheet(
      slug: 'double',
      name: 'Double',
      mechanic: GameMechanic.colors,
      mechanicConfirmed: true,
      publisher: '1win Games',
      publisherSource: _onArtwork,
      estimatedRtp: 0.95,
      estimateSource: 'slotcatalog.com (Double, 1Win Games), 24/12/2026',
      rules:
          'Une roue de cases colorées tourne : Noir ×2, Rouge ×2, Blanc ×14 (selon slotcatalog.com). Nombre '
          'de cases de chaque couleur à relever dans le jeu.',
      note:
          'Une autre source appelle Vert la couleur ×14. Avec 7 noires, 7 rouges et 1 blanche, le RTP serait de '
          '93,3 %, pas 95 % : la composition de la roue reste une hypothèse.',
    ),
    const GameSheet(
      slug: 'colors',
      name: 'Colors',
      mechanic: GameMechanic.colors,
      rules: 'Tirage de couleurs aux probabilités inégales : composition à relever dans le jeu.',
    ),
    const GameSheet(
      slug: 'thimbles',
      name: 'Thimbles',
      mechanic: GameMechanic.custom,
      mechanicConfirmed: true,
      publisher: '1xGames',
      publisherSource: 'Sites d\'avis 1xBet',
      estimatedRtp: 0.96,
      estimatedMax: 2.88,
      estimateSource: 'Sites d\'avis 1xBet (deposit1xbetindia.com, qttar.com), 24/12/2026',
      rules:
          '3 gobelets. Mode 1 balle : ×2,88 si la balle est sous le gobelet choisi. Mode 2 balles : ×1,44 si '
          'l\'une des deux balles est sous le gobelet choisi.',
      note: 'RTP CALCULÉ : 2,88 × 1/3 = 1,44 × 2/3 = 96 %. Une source isolée donne ×2,5 : écartée.',
    ),
    const GameSheet(
      slug: 'kingthimbles',
      name: 'King Thimbles',
      mechanic: GameMechanic.thimbles,
      mechanicConfirmed: true,
      publisher: 'Pixmove',
      publisherSource: _onArtwork,
      estimatedRtp: 0.95,
      estimatedMax: 2.85,
      estimateSource: 'Sources secondaires (sites d\'avis), 24/12/2026 : RTP 95 %, gain ×2,85 = 0,95 × 3 gobelets',
      rules: 'Une balle est cachée sous un gobelet parmi n ; le joueur désigne un gobelet.',
    ),
    // ----- Paris personnalisés (probabilités relevées par l'admin)
    const GameSheet(
      slug: 'penalty',
      name: 'Penalty',
      mechanic: GameMechanic.custom,
      publisher: '1win Games',
      publisherSource: _onArtwork,
      estimatedRtp: 0.96,
      estimatedMax: 30.72,
      estimateSource:
          'Échelle ×1,92 → ×30,72 donnée de façon concordante par plusieurs sites tiers (penaltyshootoutonline.com, '
          'penaltycasinogame.com, wolfbet.com), 24/12/2026 ; non publiée par 1win Games',
      rules:
          'Série de 5 tirs au but. Chaque but augmente le multiplicateur (×1,92, ×3,84, ×7,68, ×15,36, ×30,72 '
          'selon des sites tiers) ; le joueur peut encaisser après chaque but ; un arrêt du gardien fait perdre la mise.',
    ),
    const GameSheet(
      slug: 'penaltyduel',
      name: 'Penalty Duel',
      mechanic: GameMechanic.custom,
      mechanicConfirmed: true,
      publisher: 'BGaming',
      publisherSource: 'bgaming.com',
      rtp: 0.9614,
      maxMultiplier: 4860,
      source: 'https://www.bgaming.com/games/penalty-duel',
      checkedOn: _checked,
      rules:
          'Duel de tirs au but. Multiplicateurs du tireur : ×2, ×3, ×4, ×6, ×8, ×9, ×12, ×15 ; du gardien : '
          '×1,2, ×1,3, ×1,5, ×1,9, ×2, ×2,1, ×2,3, ×2,5. Option « Chance x5 » et achat de bonus (selon l\'éditeur).',
      officialMultipliers: [2, 3, 4, 6, 8, 9, 12, 15],
      note:
          'La probabilité de chaque multiplicateur n\'est pas publiée. Volatilité moyenne (éditeur). Le « RTP '
          'live 7 jours » affiché par l\'éditeur est une mesure observée, pas le RTP théorique.',
    ),
    const GameSheet(
      slug: 'gogoal',
      name: 'Go Goal',
      mechanic: GameMechanic.custom,
      rules: 'Règles non documentées : recopiez chaque pari du jeu (probabilité et multiplicateur).',
    ),
    const GameSheet(
      slug: 'punchit',
      name: 'Punch It',
      mechanic: GameMechanic.custom,
      publisher: '100HP Gaming',
      publisherSource: 'slotcatalog.com',
      estimatedRtp: 0.96,
      estimatedMax: 388,
      estimateSource: 'slotcatalog.com (RTP 96 %, gain max ×388, parcours de 9 étapes), 24/12/2026',
      rules:
          'Parcours de 9 combats : chaque coup réussi augmente le multiplicateur, jusqu\'à ×388 au bout ; le joueur '
          'peut encaisser à tout moment ; un échec fait perdre la mise (selon slotcatalog.com).',
    ),
  ])
    s.slug: s,
};

/// Fiche d'un jeu par son identifiant ; fiche « inconnue » si absent du catalogue.
GameSheet sheetFor(String slug, String name) =>
    gameCatalog[slug] ??
    GameSheet(
      slug: slug,
      name: name,
      mechanic: GameMechanic.none,
      rules: 'Jeu absent du catalogue : règles à documenter.',
    );
