import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Checks the Firestore document `config/app` and tells the user when a newer
/// version of the app is available.
///
/// Fields of `config/app` (edit them in the Firebase console):
///  - latestVersion (string, ex "1.1.0"): the newest published version.
///    Older apps show a dialog the user can dismiss.
///  - minVersion (string, optional): apps older than this MUST update; the
///    dialog can't be dismissed.
///  - updateUrl (string): where to download the new version (your APKPure page).
///  - message (string, optional): text shown in the dialog (new features...).
Future<void> checkForUpdate(BuildContext context) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final snapshot =
        await FirebaseFirestore.instance.collection('config').doc('app').get();
    final data = snapshot.data();
    if (data == null) return;

    final current = info.version;
    final latest = data['latestVersion'] as String?;
    final minimum = data['minVersion'] as String?;
    final url = (data['updateUrl'] as String?) ?? '';
    final message = (data['message'] as String?) ?? '';

    final mustUpdate = minimum != null && isOlderVersion(current, minimum);
    final canUpdate = latest != null && isOlderVersion(current, latest);
    if (!mustUpdate && !canUpdate) return;
    if (!context.mounted) return;

    final body = StringBuffer(message.isNotEmpty
        ? message
        : 'Une nouvelle version de N23 est disponible avec de nouvelles fonctionnalités.');
    if (mustUpdate) {
      body.write('\n\nPour continuer à utiliser N23, installez la dernière version.');
    }
    if (latest != null) {
      body.write('\n\nVotre version : $current  •  Nouvelle version : $latest');
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !mustUpdate,
      builder: (context) => PopScope(
        canPop: !mustUpdate,
        child: AlertDialog(
          title: Text(mustUpdate ? 'Mise à jour obligatoire' : 'Mise à jour disponible'),
          content: Text(body.toString()),
          actions: [
            if (!mustUpdate)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Plus tard'),
              ),
            // No link published: the Telegram channel tells where to download.
            if (url.isNotEmpty || mustUpdate)
              ElevatedButton(
                onPressed: () => launchUrl(
                  Uri.parse(url.isNotEmpty ? url : 'https://t.me/n23pronos'),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Mettre à jour'),
              ),
          ],
        ),
      ),
    );
  } catch (_) {
    // Offline or no config yet: stay silent, the app works normally.
  }
}

/// True when version [a] is strictly older than [b] ("1.0.9" < "1.1.0").
bool isOlderVersion(String a, String b) {
  List<int> parts(String v) =>
      v.split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}
