import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/update_checker.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

/// Admin tool: announces the version of THIS app as the newest one.
///
/// Workflow for a new release:
///  1. Raise the version in pubspec.yaml, build the signed APK, upload it to
///     APKPure.
///  2. Install that new version, sign in as admin, open this screen and tap
///     "Publier". Every older app then shows the update dialog at its next
///     launch — a blocking one if "obligatoire" is on.
class AdminUpdateScreen extends StatefulWidget {
  const AdminUpdateScreen({super.key});

  @override
  State<AdminUpdateScreen> createState() => _AdminUpdateScreenState();
}

class _AdminUpdateScreenState extends State<AdminUpdateScreen> {
  final _doc = FirebaseFirestore.instance.collection('config').doc('app');
  final _url = TextEditingController();
  final _message = TextEditingController(
    text: 'Une nouvelle version de N23 est disponible avec de nouvelles fonctionnalités.',
  );
  String _version = '…';
  String _published = '';
  bool _mandatory = true;
  bool _busy = false;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final info = await PackageInfo.fromPlatform();
    String published = '';
    try {
      final snap = await _doc.get();
      final data = snap.data();
      if (data != null) {
        _url.text = (data['updateUrl'] as String?) ?? '';
        final msg = data['message'] as String?;
        if (msg != null && msg.isNotEmpty) _message.text = msg;
        published = 'Dernière publiée : ${data['latestVersion'] ?? '—'}'
            '${data['minVersion'] != null ? ' (minimum ${data['minVersion']})' : ''}';
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _version = info.version;
      _published = published;
    });
  }

  Future<void> _publish() async {
    final url = _url.text.trim();
    if (url.isEmpty || !url.startsWith('https://')) {
      setState(() {
        _feedbackIsError = true;
        _feedback = "Indiquez le lien de téléchargement (https://…), par exemple votre page APKPure.";
      });
      return;
    }
    // Never publish an older version than the one already announced.
    try {
      final current = (await _doc.get()).data()?['latestVersion'] as String?;
      if (current != null && isOlderVersion(_version, current)) {
        setState(() {
          _feedbackIsError = true;
          _feedback = 'Cette app est en version $_version, plus ancienne que la version $current déjà annoncée. Installez la dernière version avant de publier.';
        });
        return;
      }
    } catch (_) {}
    if (_mandatory) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mise à jour obligatoire ?'),
          content: Text(
            "Tous les utilisateurs d'une version plus ancienne que $_version seront bloqués jusqu'à ce qu'ils installent la nouvelle version.\n\nConfirmez que la version $_version est bien APPROUVÉE et téléchargeable sur APKPure.",
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Oui, obliger')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await _doc.set({
        'latestVersion': _version,
        // Mandatory: apps older than this version can't be used until updated.
        if (_mandatory) 'minVersion': _version,
        'updateUrl': url,
        'message': _message.text.trim(),
        'publishedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _feedbackIsError = false;
        _feedback = 'Version $_version publiée'
            '${_mandatory ? ' : les anciennes versions devront se mettre à jour.' : '.'}';
        _published = 'Dernière publiée : $_version${_mandatory ? ' (minimum $_version)' : ''}';
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = e.code == 'permission-denied'
            ? "Refusé : connectez-vous en admin et vérifiez que les règles Firestore sont publiées."
            : 'Erreur : ${e.code}';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Emergency exit: lifts the forced update (e.g. published too early).
  Future<void> _removeMandatory() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await _doc.update({'minVersion': FieldValue.delete()});
      if (!mounted) return;
      setState(() {
        _feedbackIsError = false;
        _feedback = "Obligation retirée : les anciennes versions peuvent de nouveau s'ouvrir.";
        _published = _published.replaceAll(RegExp(r' \(minimum [^)]*\)'), '');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Action refusée (êtes-vous connecté en admin ?).';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
                    'MISE À JOUR',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.screenTitle,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDecoration(radius: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Version de cette app : $_version',
                      style: AppTextStyles.leagueName.copyWith(fontSize: 16)),
                  if (_published.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(_published,
                        style: AppTextStyles.chip.copyWith(color: AppColors.textGrey)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Lien de téléchargement (APKPure)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Message affiché aux utilisateurs',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: _mandatory,
              onChanged: _busy ? null : (v) => setState(() => _mandatory = v),
              title: const Text('Mise à jour obligatoire'),
              subtitle: const Text(
                "Les utilisateurs d'une ancienne version ne peuvent plus utiliser "
                "l'app tant qu'ils ne l'ont pas mise à jour.",
              ),
              contentPadding: EdgeInsets.zero,
            ),
            if (_feedback != null) ...[
              const SizedBox(height: 8),
              Text(
                _feedback!,
                style: TextStyle(
                  color: _feedbackIsError ? AppColors.fail : AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _publish,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Publier cette version'),
            ),
            TextButton(
              onPressed: _busy ? null : _removeMandatory,
              child: const Text(
                "Retirer l'obligation (débloquer les anciennes versions)",
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "À faire seulement APRÈS que le nouvel APK est APPROUVÉ sur APKPure, avec cette "
              "version installée sur votre téléphone.",
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
            ),
          ],
        ),
      ),
    );
  }
}
