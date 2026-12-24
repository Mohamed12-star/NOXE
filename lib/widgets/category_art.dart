import 'dart:math' as math;

import 'package:flutter/material.dart';

// ============================================================ tuiles du menu

/// Tuile de catégorie illustrée (même style que CASINO) : icône et titre à
/// gauche, illustration à droite coupée en diagonale.
class IllustratedTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget art;
  final VoidCallback onTap;

  const IllustratedTile({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.art,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // L'effet d'appui est dessiné AU-DESSUS de la tuile (dernier enfant du
    // Stack) : sous le fond opaque, il était invisible et l'appui semblait
    // ne pas avoir été pris en compte.
    return Container(
      height: 92,
      decoration: BoxDecoration(
        color: const Color(0xFFFBFAF0),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE6E8EE)),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            PositionedDirectional(
              top: 0,
              bottom: 0,
              end: 0,
              width: 150,
              child: ClipPath(clipper: _DiagonalClipper(isRtl(context)), child: art),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 20, end: 140),
                child: Row(
                  children: [
                    Icon(icon, color: iconColor, size: 28),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  splashColor: const Color(0x22E8590C),
                  highlightColor: const Color(0x14E8590C),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool isRtl(BuildContext context) => Directionality.of(context) == TextDirection.rtl;

class _DiagonalClipper extends CustomClipper<Path> {
  final bool rtl;

  _DiagonalClipper(this.rtl);

  @override
  Path getClip(Size size) {
    final cut = size.width * 0.32;
    return rtl
        ? (Path()
            ..moveTo(0, 0)
            ..lineTo(size.width - cut, 0)
            ..lineTo(size.width, size.height)
            ..lineTo(0, size.height)
            ..close())
        : (Path()
            ..moveTo(cut, 0)
            ..lineTo(size.width, 0)
            ..lineTo(size.width, size.height)
            ..lineTo(0, size.height)
            ..close());
  }

  @override
  bool shouldReclip(covariant _DiagonalClipper oldClipper) => oldClipper.rtl != rtl;
}

/// Illustration de chaque catégorie (titre sans le suffixe « VIP »).
Widget categoryArt(String baseTitle) => switch (baseTitle) {
  'COTE 1,5+' => const _StadiumArt(),
  'COTE 2+' => const _PitchArt(),
  'COTE 5+' => const _StarsArt(),
  'COTE 50+' => const _FireArt(),
  'DÉFI MONTANT' => const _MoneyArt(),
  'CASINO' => Image.asset('assets/casino/casino_tile.jpg', fit: BoxFit.cover),
  _ => const _PitchArt(),
};

// ------------------------------------------------------------ illustrations

Widget _glowIcon(IconData icon, double size, Color color, {double angle = 0}) => Transform.rotate(
  angle: angle,
  child: Icon(
    icon,
    size: size,
    color: color,
    shadows: const [Shadow(color: Color(0x88000000), blurRadius: 8, offset: Offset(2, 3))],
  ),
);

/// Tapis de casino : feutre vert, jetons et dés.
class FeltArt extends StatelessWidget {
  const FeltArt({super.key});

  Widget _chip(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: size * 0.12),
      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))],
    ),
  );

  Widget _die(double size, double angle) => Transform.rotate(
    angle: angle,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFE53935), Color(0xFF8E0000)]),
        borderRadius: BorderRadius.circular(size * 0.2),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(2, 3))],
      ),
      child: Icon(Icons.casino_rounded, color: Colors.white, size: size * 0.72),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.2, 0.4),
          radius: 1.1,
          colors: [Color(0xFF2E9E5B), Color(0xFF14532D), Color(0xFF0B2A18)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(left: 52, bottom: 8, child: _chip(24, const Color(0xFF1E3A8A))),
          Positioned(right: 12, top: 10, child: _chip(20, const Color(0xFFF59E0B))),
          Positioned(right: 26, bottom: 6, child: _chip(17, const Color(0xFF7C3AED))),
          Positioned(left: 76, top: 8, child: _die(30, -0.35)),
          Positioned(right: 36, top: 32, child: _die(38, 0.3)),
        ],
      ),
    );
  }
}

/// COTE 1,5+ : stade bleu de nuit, projecteurs et ballon.
class _StadiumArt extends StatelessWidget {
  const _StadiumArt();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A237E), Color(0xFF3949AB), Color(0xFF2E7D32)],
          stops: [0, .6, .6],
        ),
      ),
      child: Stack(
        children: [
          for (final x in [58.0, 92.0, 126.0])
            Positioned(
              left: x,
              top: 6,
              child: Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFF59D),
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0xAAFFF59D), blurRadius: 14, spreadRadius: 4)],
                ),
              ),
            ),
          Positioned(right: 22, bottom: 8, child: _glowIcon(Icons.sports_soccer_rounded, 44, Colors.white)),
          Positioned(left: 60, bottom: 10, child: _glowIcon(Icons.stadium_rounded, 30, const Color(0xFFC5CAE9))),
        ],
      ),
    );
  }
}

/// COTE 2+ : pelouse rayée, cage et ballon.
class _PitchArt extends StatelessWidget {
  const _PitchArt();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF43A047), Color(0xFF2E7D32), Color(0xFF43A047), Color(0xFF2E7D32)],
          stops: [0, .25, .5, .75],
          tileMode: TileMode.repeated,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 18,
            top: 14,
            child: Container(
              width: 70,
              height: 40,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Positioned(left: 64, bottom: 6, child: _glowIcon(Icons.sports_soccer_rounded, 38, Colors.white)),
          Positioned(right: 8, bottom: 6, child: _glowIcon(Icons.shield_rounded, 30, const Color(0xFFB9F6CA))),
        ],
      ),
    );
  }
}

/// COTE 5+ : étoiles dorées sur fond violet.
class _StarsArt extends StatelessWidget {
  const _StarsArt();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.3, -0.2),
          radius: 1.2,
          colors: [Color(0xFF7E57C2), Color(0xFF311B92), Color(0xFF120A3A)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(right: 26, top: 14, child: _glowIcon(Icons.star_rounded, 50, const Color(0xFFFFD54F), angle: .2)),
          Positioned(left: 70, top: 8, child: _glowIcon(Icons.star_rounded, 24, const Color(0xFFFFE082), angle: -.3)),
          Positioned(left: 86, bottom: 8, child: _glowIcon(Icons.star_rounded, 30, const Color(0xFFFFCA28), angle: .1)),
          Positioned(right: 8, bottom: 6, child: _glowIcon(Icons.auto_awesome, 22, Colors.white)),
        ],
      ),
    );
  }
}

/// COTE 50+ : flammes.
class _FireArt extends StatelessWidget {
  const _FireArt();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xFFFFC107), Color(0xFFFF5722), Color(0xFFB71C1C), Color(0xFF3E0A0A)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 20,
            bottom: 2,
            child: _glowIcon(Icons.local_fire_department_rounded, 62, const Color(0xFFFFEB3B)),
          ),
          Positioned(
            left: 66,
            bottom: 4,
            child: _glowIcon(Icons.local_fire_department_rounded, 36, const Color(0xFFFFF59D)),
          ),
          const Positioned(
            right: 14,
            top: 6,
            child: Text(
              'x50',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                shadows: [Shadow(color: Color(0xAA000000), blurRadius: 6)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// DÉFI MONTANT : pièces d'or et courbe qui monte.
class _MoneyArt extends StatelessWidget {
  const _MoneyArt();

  Widget _coin(double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFFFA000)]),
      border: Border.all(color: const Color(0xFFFFF8E1), width: 2),
      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(1, 2))],
    ),
    child: Icon(Icons.attach_money_rounded, size: size * .7, color: const Color(0xFF8D5A00)),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF004D40), Color(0xFF00695C), Color(0xFF00897B)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(right: 14, top: 4, child: _glowIcon(Icons.trending_up_rounded, 46, const Color(0xFFB2FF59))),
          Positioned(left: 62, bottom: 8, child: _coin(26)),
          Positioned(left: 84, bottom: 18, child: _coin(30)),
          Positioned(right: 30, bottom: 6, child: _coin(34)),
        ],
      ),
    );
  }
}

// ============================================================ images des captures

/// Nom simplifié d'un jeu ou d'un bookmaker : « Mines+ » -> « minesplus ».
String assetSlug(String name) => name.toLowerCase().replaceAll('+', 'plus').replaceAll(RegExp('[^a-z0-9]'), '');

/// Vignettes de jeux fournies (`assets/casino/games/<slug>.jpg`).
const Set<String> _gameImages = {
  'aero',
  'appleoffortune',
  'aviator',
  'aviatrix',
  'coinflip',
  'colors',
  'crash',
  'crash1917',
  'crasher',
  'crashroyale',
  'crashx',
  'dice',
  'double',
  'dragonscrash',
  'footballmines',
  'footballx',
  'gemsmines',
  'gogoal',
  'jetx',
  'kingthimbles',
  'luckyjet',
  'maestro',
  'magicdice',
  'mimines',
  'mines',
  'mines2',
  'minesbb',
  'minesblast',
  'minesplus',
  'montante',
  'penalty',
  'penaltyduel',
  'punchit',
  'rocketon',
  'spacexy',
  'thimbles',
  'topeagle',
  'towers',
  'turbomines',
};

/// Logos de bookmakers fournis (`assets/casino/bookmakers/<slug>.jpg`).
const Set<String> _bookmakerImages = {'1win', '1xbet', '888starz', 'melbet', 'betclic', 'megapari'};

String? gameAsset(String name) {
  final s = assetSlug(name);
  return _gameImages.contains(s) ? 'assets/casino/games/$s.jpg' : null;
}

String? bookmakerAsset(String name) {
  final s = assetSlug(name);
  return _bookmakerImages.contains(s) ? 'assets/casino/bookmakers/$s.jpg' : null;
}

// ============================================================ bookmakers

/// Logo dessiné d'un bookmaker (quand aucune image n'est fournie).
class BookmakerMark extends StatelessWidget {
  final String name;

  const BookmakerMark(this.name, {super.key});

  static String _key(String n) => n.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  /// Couleur de fond conseillée pour ce bookmaker.
  static Color background(String name) => switch (_key(name)) {
    '1win' => const Color(0xFF1E2A4A),
    '1xbet' => const Color(0xFF0B3A6B),
    'betclic' => const Color(0xFFD7141A),
    'melbet' || '888starz' || 'megapari' => const Color(0xFF151515),
    _ => const Color(0xFF1A1A2E),
  };

  @override
  Widget build(BuildContext context) {
    final asset = bookmakerAsset(name);
    if (asset != null) {
      return Image.asset(asset, fit: BoxFit.cover, width: double.infinity, height: double.infinity);
    }
    const shadow = [Shadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))];
    final Widget mark = switch (_key(name)) {
      '1win' => const Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '1',
              style: TextStyle(color: Color(0xFF3D8BFF)),
            ),
            TextSpan(
              text: 'win',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, shadows: shadow),
      ),
      '1xbet' => const Text(
        '1XBET',
        style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
      ),
      'betclic' => const Text(
        'Betclic',
        style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
      ),
      'melbet' => const Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'MEL',
              style: TextStyle(color: Colors.white),
            ),
            TextSpan(
              text: 'BET',
              style: TextStyle(color: Color(0xFFFFC107)),
            ),
          ],
        ),
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
      ),
      '888starz' => const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '888',
            style: TextStyle(color: Color(0xFFE53935), fontSize: 30, fontWeight: FontWeight.w900, height: 1),
          ),
          Text(
            'STARZ',
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, height: 1.05),
          ),
        ],
      ),
      'megapari' => const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(radius: 5, backgroundColor: Color(0xFFE53935)),
              SizedBox(height: 4),
              CircleAvatar(radius: 5, backgroundColor: Color(0xFF2F80ED)),
            ],
          ),
          SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MEGAPARI',
                style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1),
              ),
              Text('SPORTS BETTING', style: TextStyle(color: Colors.white70, fontSize: 8, letterSpacing: 1.2)),
            ],
          ),
        ],
      ),
      _ => Text(
        name,
        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
      ),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: FittedBox(child: mark),
      ),
    );
  }
}

// ============================================================ jeux

/// Visuel dessiné d'un jeu de casino (quand aucune image n'est fournie).
class GameArt extends StatelessWidget {
  final String name;

  const GameArt(this.name, {super.key});

  static String _key(String n) => n.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  static ({List<Color> colors, IconData icon}) _style(String key) {
    if (key.contains('aviatrix')) {
      return (colors: const [Color(0xFF8E7CC3), Color(0xFF3B2A6B)], icon: Icons.flight_rounded);
    }
    if (key.contains('aviator') || key == 'aero') {
      return (colors: const [Color(0xFFE53935), Color(0xFF8E0000)], icon: Icons.airplanemode_active_rounded);
    }
    if (key.contains('luckyjet')) {
      return (colors: const [Color(0xFF7C4DFF), Color(0xFF311B92)], icon: Icons.rocket_launch_rounded);
    }
    if (key.contains('jetx') || key.contains('spacexy') || key.contains('rocket')) {
      return (colors: const [Color(0xFF212121), Color(0xFF000000)], icon: Icons.rocket_rounded);
    }
    if (key.contains('apple')) return (colors: const [Color(0xFF2E7D32), Color(0xFF0B3D0B)], icon: Icons.apple_rounded);
    if (key.contains('gems')) {
      return (colors: const [Color(0xFF00ACC1), Color(0xFF4A148C)], icon: Icons.diamond_rounded);
    }
    if (key.contains('mines')) {
      return (colors: const [Color(0xFF1E88E5), Color(0xFF0D2B6B)], icon: Icons.brightness_7_rounded);
    }
    if (key.contains('crash')) {
      return (colors: const [Color(0xFFFFC107), Color(0xFFE65100)], icon: Icons.trending_up_rounded);
    }
    if (key.contains('penalty') || key.contains('goal') || key.contains('football')) {
      return (colors: const [Color(0xFF43A047), Color(0xFF1B5E20)], icon: Icons.sports_soccer_rounded);
    }
    if (key.contains('dice')) return (colors: const [Color(0xFF1565C0), Color(0xFF0A1F44)], icon: Icons.casino_rounded);
    if (key.contains('plinko')) {
      return (colors: const [Color(0xFFEC407A), Color(0xFF6A1B4D)], icon: Icons.blur_on_rounded);
    }
    if (key.contains('thimble')) {
      return (colors: const [Color(0xFF5E35B1), Color(0xFF1A0E3F)], icon: Icons.emoji_food_beverage_rounded);
    }
    if (key.contains('coin')) {
      return (colors: const [Color(0xFFFFB300), Color(0xFF8D5A00)], icon: Icons.monetization_on_rounded);
    }
    if (key.contains('tower')) {
      return (colors: const [Color(0xFF26A69A), Color(0xFF004D40)], icon: Icons.layers_rounded);
    }
    const palettes = [
      [Color(0xFF6D28D9), Color(0xFF1E1B4B)],
      [Color(0xFF0EA5E9), Color(0xFF0C4A6E)],
      [Color(0xFFF97316), Color(0xFF7C2D12)],
      [Color(0xFF10B981), Color(0xFF064E3B)],
    ];
    return (colors: palettes[key.hashCode.abs() % palettes.length], icon: Icons.casino_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final asset = gameAsset(name);
    if (asset != null) {
      return Image.asset(asset, fit: BoxFit.cover, width: double.infinity, height: double.infinity);
    }
    final s = _style(_key(name));
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: s.colors),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          return Stack(
            children: [
              // Halo lumineux derrière l'icône.
              Positioned(
                top: w * .12,
                left: w * .12,
                right: w * .12,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .35), Colors.transparent]),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: w * .2,
                left: 0,
                right: 0,
                child: Transform.rotate(
                  angle: -math.pi / 16,
                  child: Icon(
                    s.icon,
                    size: w * .5,
                    color: Colors.white,
                    shadows: const [Shadow(color: Color(0x99000000), blurRadius: 10, offset: Offset(2, 4))],
                  ),
                ),
              ),
              Positioned(
                left: 4,
                right: 4,
                bottom: w * .12,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: w * .17,
                      height: 1,
                      shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
