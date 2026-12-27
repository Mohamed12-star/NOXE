import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../auth/auth_controller.dart';
import '../l10n/locale_controller.dart';
import '../services/referral_link.dart';
import '../theme/app_theme.dart';
import '../widgets/google_logo.dart';
import '../widgets/web_image.dart';
import 'admin_login_screen.dart';
import '../widgets/push_once.dart';

/// Shown before anything else in the app until the user signs in with
/// Google — see [AuthController].
///
/// The illustration area (top) is intentionally left empty for now — it
/// will hold a Lottie/SVG animation once one is provided; see
/// [_IllustrationPlaceholder].
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE8590C), Color(0xFF160800)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              // Everything scales with the screen height, so the Google button
              // is always visible on small phones and tablets alike.
              final logoHeight = (box.maxHeight * 0.2).clamp(80.0, 220.0);
              return ListenableBuilder(
                listenable: authController,
                builder: (context, _) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Column(
                      children: [
                        // Logo N23
                        Image.asset('assets/welcome/logo.png', height: logoHeight),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, area) =>
                                Center(child: _Illustration(height: area.maxHeight.clamp(0.0, 320.0))),
                          ),
                        ),
                        // Accès admin caché : appui long sur ce texte.
                        GestureDetector(
                          onLongPress: () =>
                              pushOnce(context, MaterialPageRoute(builder: (_) => const AdminLoginScreen())),
                          child: Text(
                            tr('signIn_tagline'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.screenTitle.copyWith(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const _InviteNote(),
                        const SizedBox(height: 8),
                        if (authController.lastError != null) ...[
                          Text(
                            authController.lastError!,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.chip.copyWith(color: const Color(0xFFFFB4A8)),
                          ),
                          const SizedBox(height: 16),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: authController.busy ? null : authController.signInWithGoogle,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.textDark,
                              // Reste blanc pendant la connexion (pas de bouton grisé).
                              disabledBackgroundColor: Colors.white,
                              disabledForegroundColor: AppColors.textDark,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                              elevation: 0,
                            ),
                            icon: authController.busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const GoogleLogo(size: 20),
                            label: Text(
                              authController.busy ? 'Connexion en cours…' : tr('signIn_google'),
                              style: AppTextStyles.leagueName,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Arrivé par un lien de parrainage : rappelle que le parrainage s'activera
/// tout seul après la connexion.
class _InviteNote extends StatelessWidget {
  const _InviteNote();

  static final Future<String?> _code = ReferralLink.pending();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _code,
      builder: (context, snap) {
        final code = snap.data;
        if (code == null) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(
            '🎁 Un ami vous invite (code $code). Connectez-vous : le parrainage s\'active tout seul.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35),
          ),
        );
      },
    );
  }
}

/// The welcome animation (the footballer with the ball).
///
/// `assets/welcome/footballer.svg` uses SVG (SMIL) animations, which Flutter's
/// own SVG renderer can't play — it would only show a still frame. So it is
/// displayed in a transparent WebView, which plays them. If anything fails
/// (no WebView, missing file), the area just stays empty.
class _Illustration extends StatefulWidget {
  final double height;

  const _Illustration({required this.height});

  @override
  State<_Illustration> createState() => _IllustrationState();
}

class _IllustrationState extends State<_Illustration> {
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _load();
  }

  Future<void> _load() async {
    try {
      final svg = await rootBundle.loadString('assets/welcome/team.svg');
      final html =
          '<!doctype html><html><head>'
          '<meta name="viewport" content="width=device-width, initial-scale=1">'
          '<style>html,body{margin:0;padding:0;width:100%;height:100%;'
          'background:transparent;overflow:hidden}'
          'svg{width:100%;height:100%;display:block}</style></head>'
          '<body>$svg</body></html>';
      final controller = WebViewController()
        ..setBackgroundColor(Colors.transparent)
        ..setJavaScriptMode(JavaScriptMode.disabled)
        ..loadHtmlString(html);
      if (mounted) setState(() => _controller = controller);
    } catch (_) {
      // Keep the empty placeholder.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      // Le navigateur affiche le SVG animé lui-même (rapide dans la PWA).
      return browserImage('assets/assets/welcome/team.svg', height: widget.height);
    }
    final controller = _controller;
    if (controller == null) return SizedBox(height: widget.height);
    return SizedBox(
      height: widget.height,
      // The animation is decoration only: ignore touches. It loads in the
      // background and fades in, so it never delays the screen itself.
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 500),
          builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
          child: WebViewWidget(controller: controller),
        ),
      ),
    );
  }
}
