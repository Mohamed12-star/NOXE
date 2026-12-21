import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/vip_plans.dart';
import '../services/keys_export.dart';
import '../services/vip_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/rtl_icons.dart';

/// Admin tool for VIP activation keys:
///  - generate keys (a formule, or any number of days);
///  - see which keys were activated, when, until when, and how many times
///    they were restored;
///  - look up a key a customer sends you, and create a replacement key with
///    the days they have left.
class AdminKeysScreen extends StatefulWidget {
  const AdminKeysScreen({super.key});

  @override
  State<AdminKeysScreen> createState() => _AdminKeysScreenState();
}

class _AdminKeysScreenState extends State<AdminKeysScreen> {
  // No look-alike characters (0/O, 1/I).
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _quantities = [1, 5, 10, 20, 50];

  final _keys = FirebaseFirestore.instance.collection('activation_keys');

  VipPlan _plan = kMonthlyPlan;
  bool _custom = false;
  final _daysController = TextEditingController(text: '30');
  int _quantity = 10;
  bool _busy = false;
  String? _error;
  List<String> _generated = [];
  List<Map<String, Object?>> _generatedRows = [];
  bool _exportUnusedOnly = true;

  final _lookupController = TextEditingController();
  DocumentSnapshot<Map<String, dynamic>>? _found;
  String? _lookupMessage;

  @override
  void dispose() {
    _daysController.dispose();
    _lookupController.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  String _randomKey(Random random) => List.generate(
        VipController.keyLength,
        (_) => _alphabet[random.nextInt(_alphabet.length)],
      ).join();

  static String display(String key) =>
      'N23-${key.substring(0, 4)}-${key.substring(4, 8)}-${key.substring(8, 12)}';

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  int get _days => _custom ? (int.tryParse(_daysController.text.trim()) ?? 0) : _plan.days;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------- generate ----------

  Future<void> _generate() async {
    final days = _days;
    if (days < 1 || days > 365) {
      setState(() => _error = 'Choisissez une durée entre 1 et 365 jours.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _generated = [];
    });
    try {
      final random = Random.secure();
      final keys = <String>{};
      while (keys.length < _quantity) {
        keys.add(_randomKey(random));
      }
      final batch = FirebaseFirestore.instance.batch();
      for (final key in keys) {
        batch.set(_keys.doc(key), {
          'plan': _custom ? 'custom' : _plan.id,
          'days': days,
          'used': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
      if (!mounted) return;
      setState(() {
        _generated = keys.map(display).toList();
        _generatedRows = [
          for (final k in keys)
            {
              'key': k,
              'plan': _custom ? 'custom' : _plan.id,
              'days': days,
              'status': 'non_activee',
            },
        ];
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code == 'permission-denied'
          ? "Refusé : vérifiez que vous êtes connecté en admin et que les règles Firestore sont publiées."
          : 'Erreur : ${e.code}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Erreur : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _stamp() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}';
  }

  Future<void> _shareRows(List<Map<String, Object?>> rows, {required bool csv}) async {
    if (rows.isEmpty) {
      _snack('Aucune clé à exporter.');
      return;
    }
    try {
      await KeysExport.share(
        'cles-n23-${_stamp()}.${csv ? 'csv' : 'txt'}',
        csv ? KeysExport.toCsv(rows) : KeysExport.toTxt(rows),
        csv ? 'text/csv' : 'text/plain',
      );
    } catch (_) {
      _snack('Export impossible.');
    }
  }

  /// Exports every key stored in Firestore (or only the not-yet-activated ones).
  Future<void> _exportStored({required bool csv}) async {
    setState(() => _busy = true);
    try {
      final snap = await _keys.get();
      final now = DateTime.now();
      final rows = <Map<String, Object?>>[];
      for (final doc in snap.docs) {
        final d = doc.data();
        final used = d['used'] == true;
        if (_exportUnusedOnly && used) continue;
        final end = d['expiresAt'];
        final status = !used
            ? 'non_activee'
            : d['replacedBy'] != null
                ? 'remplacee'
                : (end is Timestamp && end.toDate().isBefore(now))
                    ? 'terminee'
                    : 'active';
        rows.add({
          'key': doc.id,
          'plan': d['plan'],
          'days': d['days'],
          'status': status,
          'usedAt': d['usedAt'] is Timestamp ? _date((d['usedAt'] as Timestamp).toDate()) : '',
          'expiresAt': end is Timestamp ? _date(end.toDate()) : '',
          'email': d['email'],
        });
      }
      rows.sort((a, b) => '${a['key']}'.compareTo('${b['key']}'));
      await _shareRows(rows, csv: csv);
    } catch (_) {
      _snack('Export impossible (droits admin ?).');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyAll() async {
    await Clipboard.setData(ClipboardData(text: _generated.join('\n')));
    _snack('Clés copiées');
  }

  // ---------- look up / replace ----------

  Future<void> _lookup() async {
    FocusScope.of(context).unfocus();
    final key = VipController.normalizeKey(_lookupController.text);
    if (key.length != VipController.keyLength) {
      setState(() {
        _found = null;
        _lookupMessage = 'Clé incomplète.';
      });
      return;
    }
    try {
      final doc = await _keys.doc(key).get();
      if (!mounted) return;
      setState(() {
        _found = doc.exists ? doc : null;
        _lookupMessage = doc.exists ? null : 'Aucune clé trouvée.';
      });
    } catch (_) {
      if (mounted) setState(() => _lookupMessage = 'Recherche impossible (droits admin ?).');
    }
  }

  /// Creates a new key with the days left on [doc], and cancels the old key's
  /// ability to be restored, so only one phone keeps using it.
  Future<void> _replace(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data() ?? {};
    final stamp = data['expiresAt'];
    if (stamp is! Timestamp) {
      _snack("Cette clé n'a pas de date de fin : elle n'a pas encore été activée.");
      return;
    }
    final left = stamp.toDate().difference(DateTime.now());
    if (left.inHours < 1) {
      _snack('Cet abonnement est terminé : rien à remplacer.');
      return;
    }
    final days = (left.inHours / 24).ceil();

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Créer une clé de remplacement ?'),
        content: Text(
          'Il reste $days jour(s) à ce client (fin le ${_date(stamp.toDate())}).\n\n'
          "Une nouvelle clé de $days jour(s) sera créée, et l'ancienne sera "
          'annulée : le compte actuel perd son accès VIP. À utiliser seulement si '
          'le client a changé de compte ou si la clé a été partagée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Créer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final newKey = _randomKey(Random.secure());
      final batch = FirebaseFirestore.instance.batch();
      batch.set(_keys.doc(newKey), {
        'plan': 'replacement',
        'days': days,
        'used': false,
        'replaces': doc.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.update(doc.reference, {
        'expiresAt': Timestamp.now(),
        'replacedBy': newKey,
        'replacedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Nouvelle clé'),
          content: SelectableText(
            '${display(newKey)}\n\nValable $days jour(s) après activation.',
            style: const TextStyle(fontSize: 15, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: display(newKey)));
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Copier'),
            ),
          ],
        ),
      );
    } catch (_) {
      _snack('Action refusée (droits admin ?).');
    }
  }

  Widget _keyTile(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    final usedAt = data['usedAt'];
    final expiresAt = data['expiresAt'];
    final used = data['used'] == true;
    final now = DateTime.now();

    String status;
    Color color;
    if (!used) {
      status = 'Non activée • ${data['days']} jours';
      color = AppColors.textGrey;
    } else if (expiresAt is Timestamp) {
      final end = expiresAt.toDate();
      final left = end.difference(now);
      if (data['replacedBy'] != null) {
        status = 'Remplacée par ${display(data['replacedBy'] as String)}';
        color = AppColors.textGrey;
      } else if (left.isNegative) {
        status = 'Terminée le ${_date(end)}';
        color = AppColors.fail;
      } else {
        status = 'Active jusqu\'au ${_date(end)} (${(left.inHours / 24).ceil()} j)';
        color = AppColors.success;
      }
    } else {
      status = 'Activée (ancienne clé, sans date de fin)';
      color = AppColors.textGrey;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: cardDecoration(radius: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  display(doc.id),
                  style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(status, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
                if (usedAt is Timestamp)
                  Text(
                    'Activée le ${_date(usedAt.toDate())}\n'
                    'Compte : ${(data['email'] as String?)?.isNotEmpty == true ? data['email'] : 'inconnu'}',
                    style: AppTextStyles.chip.copyWith(color: AppColors.textGrey, fontSize: 11),
                  ),
              ],
            ),
          ),
          if (used && expiresAt is Timestamp && data['replacedBy'] == null)
            TextButton(
              onPressed: () => _replace(doc),
              child: const Text('Remplacer'),
            ),
        ],
      ),
    );
  }

  // ---------- UI ----------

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
                    'CLÉS VIP',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.screenTitle,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 16),
            Text('Durée', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final plan in kVipPlans)
                  ChoiceChip(
                    label: Text('${plan.title} (${plan.days} j)'),
                    selected: !_custom && _plan.id == plan.id,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                              _custom = false;
                              _plan = plan;
                            }),
                  ),
                ChoiceChip(
                  label: const Text('Personnalisée'),
                  selected: _custom,
                  onSelected: _busy ? null : (_) => setState(() => _custom = true),
                ),
              ],
            ),
            if (_custom) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _daysController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de jours',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text('Nombre de clés', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final q in _quantities)
                  ChoiceChip(
                    label: Text('$q'),
                    selected: _quantity == q,
                    onSelected: _busy ? null : (_) => setState(() => _quantity = q),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _busy ? null : _generate,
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
                  : const Text('Générer les clés'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.fail)),
            ],
            if (_generated.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_generated.length} clés créées',
                      style: AppTextStyles.leagueName.copyWith(fontSize: 15),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _copyAll,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Tout copier'),
                  ),
                  IconButton(
                    tooltip: 'Exporter en .txt',
                    onPressed: () => _shareRows(_generatedRows, csv: false),
                    icon: const Icon(Icons.description_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Exporter en .csv',
                    onPressed: () => _shareRows(_generatedRows, csv: true),
                    icon: const Icon(Icons.table_chart_outlined, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: cardDecoration(radius: 16),
                child: SelectableText(
                  _generated.join('\n'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14, height: 1.7),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Donnez une clé à un seul client. Chaque clé ne s\'active qu\'une fois.',
                style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
              ),
            ],
            const SizedBox(height: 28),
            Text('Exporter les clés', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Un fichier avec une clé par ligne, à envoyer où vous voulez '
              '(WhatsApp, Drive, e-mail...). Le .csv ajoute la formule, les dates et le compte.',
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Non activées'),
                  selected: _exportUnusedOnly,
                  onSelected: (_) => setState(() => _exportUnusedOnly = true),
                ),
                ChoiceChip(
                  label: const Text('Toutes les clés'),
                  selected: !_exportUnusedOnly,
                  onSelected: (_) => setState(() => _exportUnusedOnly = false),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _exportStored(csv: false),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Exporter .txt'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _exportStored(csv: true),
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: const Text('Exporter .csv'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text('Vérifier une clé', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Collez la clé qu\'un client vous envoie pour voir sa date d\'activation '
              'et sa date de fin.',
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _lookupController,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    onSubmitted: (_) => _lookup(),
                    decoration: const InputDecoration(
                      hintText: 'N23-XXXX-XXXX-XXXX',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _lookup, child: const Text('Chercher')),
              ],
            ),
            if (_lookupMessage != null) ...[
              const SizedBox(height: 8),
              Text(_lookupMessage!, style: const TextStyle(color: AppColors.fail)),
            ],
            if (_found != null) ...[
              const SizedBox(height: 10),
              _keyTile(_found!),
            ],
            const SizedBox(height: 28),
            Text('Clés activées (50 dernières)',
                style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
            const SizedBox(height: 10),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _keys.orderBy('usedAt', descending: true).limit(50).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Impossible de charger la liste (droits admin ?).',
                    style: AppTextStyles.chip.copyWith(color: AppColors.fail),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return Text(
                    'Aucune clé activée pour le moment.',
                    style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                  );
                }
                return Column(children: [for (final doc in docs) _keyTile(doc)]);
              },
            ),
          ],
        ),
      ),
    );
  }
}
