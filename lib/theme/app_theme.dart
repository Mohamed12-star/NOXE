import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Centralized color palette for the pronostics app.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFFFFA726);
  static const Color primaryDark = Color(0xFFFF9800);
  static const Color success = Color(0xFF2ECE89);
  static const Color fail = Color(0xFFFF5252);
  static const Color pending = Color(0xFFFFA726);

  static const Color cardBackground = Colors.white;
  static const Color screenBackground = Color(0xFFF8F9FA);

  static const Color textDark = Color(0xFF1A1A2E);
  static const Color textGrey = Color(0xFF9AA0A6);

  static const Color recentTab = Color(0xFFFFC107);
  static const Color historiqueTab = Color(0xFFFF7043);

  static const Color datePillBackground = Color(0xFF1A1A2E);

  // Root bottom navigation tabs.
  static const Color gratuitTab = Color(0xFF2ECE89);
  static const Color codePromoTab = Color(0xFFFFC107);
  static const Color vipTab = Color(0xFF8E24AA);
  static const Color annoncesTab = Color(0xFF42A5F5);
}

/// Reusable text styles in Poppins (bundled in assets/fonts).
///
/// These are `static final` (computed once and cached) rather than `get`
/// (recomputed on every access) — with dozens of Text widgets rebuilding
/// per frame across the app, recreating a fresh
/// [TextStyle] object for every single one of them on every rebuild is
/// wasted work that adds up to visible jank, especially in Flutter's
/// slower web debug mode.
class AppTextStyles {
  AppTextStyles._();

  static final TextStyle categoryTitle = TextStyle(fontFamily: 'Poppins', 
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
    letterSpacing: 0.3,
  );

  static final TextStyle screenTitle = TextStyle(fontFamily: 'Poppins', 
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
    letterSpacing: 0.2,
  );

  static final TextStyle leagueName = TextStyle(fontFamily: 'Poppins', 
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  static final TextStyle teamName = TextStyle(fontFamily: 'Poppins', 
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textDark,
  );

  static final TextStyle score = TextStyle(fontFamily: 'Poppins', 
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  static final TextStyle predictionLabel = TextStyle(fontFamily: 'Poppins', 
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  static final TextStyle odds = TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white);

  static final TextStyle chip = TextStyle(fontFamily: 'Poppins', 
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: AppColors.textDark,
  );

  static final TextStyle bottomNav = TextStyle(fontFamily: 'Poppins', 
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
}

/// App-wide [ThemeData].
class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final base = ThemeData(useMaterial3: true, fontFamily: 'Poppins', colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary));

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.screenBackground,
      textTheme: base.textTheme.apply(fontFamily: 'Poppins'),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      // Web (PWA) : pages ouvertes plus vite. Les animations par défaut durent
      // 450 ms (Android) et 500 ms (iPhone), ce qui donne l'impression que
      // l'appui n'a pas été pris en compte.
      pageTransitionsTheme: kIsWeb ? _webTransitions : base.pageTransitionsTheme,
    );
  }

  static const _webTransitions = PageTransitionsTheme(
    builders: {
      // iPhone : même glissement qu'iOS (et retour en balayant depuis le bord).
      TargetPlatform.iOS: _QuickCupertinoTransitions(),
      TargetPlatform.macOS: _QuickCupertinoTransitions(),
      TargetPlatform.android: _QuickFadeTransitions(),
      TargetPlatform.windows: _QuickFadeTransitions(),
      TargetPlatform.linux: _QuickFadeTransitions(),
      TargetPlatform.fuchsia: _QuickFadeTransitions(),
    },
  );
}

class _QuickCupertinoTransitions extends CupertinoPageTransitionsBuilder {
  const _QuickCupertinoTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);
}

/// Fondu avec une légère montée : peu coûteux à dessiner, même sur un petit téléphone.
class _QuickFadeTransitions extends PageTransitionsBuilder {
  const _QuickFadeTransitions();

  static final _rise = Tween(begin: const Offset(0, 0.03), end: Offset.zero);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: _rise.animate(curved), child: child),
    );
  }
}

/// A soft, elevated card decoration shared by menu and match cards.
BoxDecoration cardDecoration({double radius = 24}) {
  return BoxDecoration(
    color: AppColors.cardBackground,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
  );
}
