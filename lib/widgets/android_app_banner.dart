import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// APK served next to the PWA (build/web/n23-pronos.apk on Vercel).
const String defaultApkPath = 'n23-pronos.apk';

const String _dismissedKey = 'android_app_banner_dismissed';

/// True when the PWA runs in a browser on an Android phone.
bool get isAndroidWeb =>
    kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Download link of the Android app: `config/app.apkUrl` in Firestore when
/// set (an APKPure page, for example), otherwise the APK hosted with the PWA.
Future<Uri> androidApkUri() async {
  try {
    final data =
        (await FirebaseFirestore.instance.collection('config').doc('app').get())
            .data();
    final url = (data?['apkUrl'] as String?)?.trim() ?? '';
    if (url.isNotEmpty) return Uri.parse(url);
  } catch (_) {
    // Offline: fall back to the hosted APK.
  }
  return Uri.base.resolve('/$defaultApkPath');
}

Future<void> openAndroidDownload() async {
  await launchUrl(await androidApkUri(), mode: LaunchMode.externalApplication);
}

/// Banner shown at the top of the PWA on Android, offering the real app.
/// Closing it hides it on this phone; the drawer keeps a download entry.
class AndroidAppBanner extends StatefulWidget {
  const AndroidAppBanner({super.key, this.force = false});

  /// Shows the banner whatever the platform (tests).
  final bool force;

  @override
  State<AndroidAppBanner> createState() => _AndroidAppBannerState();
}

class _AndroidAppBannerState extends State<AndroidAppBanner> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.force || isAndroidWeb) _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted && !(prefs.getBool(_dismissedKey) ?? false)) {
      setState(() => _visible = true);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _visible = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissedKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1446),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.android_rounded, color: Color(0xFF3DDC84), size: 30),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Installez l'application Android",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Plus rapide, avec les notifications.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: openAndroidDownload,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('Télécharger'),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: _dismiss,
            icon: const Icon(
              Icons.close_rounded,
              color: Colors.white70,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}
