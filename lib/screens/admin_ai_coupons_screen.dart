import 'dart:async';

import 'package:flutter/material.dart';

import '../data/bookmakers.dart';
import '../services/api_client.dart';
import '../services/coupons_repository.dart';
import '../services/football_data_api.dart';
import '../theme/app_theme.dart';
import '../widgets/remote_image.dart';

/// Agent IA (admin) : ChatGPT choisit les matchs et les paris du jour, le
/// serveur ajoute logos et drapeaux, puis l'admin relit le brouillon et publie
/// dans Gratuit et VIP.
class AdminAiCouponsScreen extends StatefulWidget {
  const AdminAiCouponsScreen({super.key, this.montante});

  /// Montante du Défi Montant : un seul coupon, pour ce jour, à cette cote.
  /// Après publication, l'écran renvoie la cote totale du coupon.
  final MontanteRequest? montante;

  @override
  State<AdminAiCouponsScreen> createState() => _AdminAiCouponsScreenState();
}

enum _Phase { loading, idle, running, ready, publishing }

/// Un jour du Défi Montant à créer avec l'IA.
class MontanteRequest {
  const MontanteRequest({required this.day, required this.target, this.challenge = 'recent'});

  final int day;
  final double target;
  final String challenge;

  Map<String, Object> toJson() => {'day': day, 'target': target, 'challenge': challenge};
}

String _fr(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

/// Nom lisible d'une catégorie (« MONTANT-recent-J3 » -> « Défi Montant — Jour 3 »).
String _catLabel(String category) {
  final m = RegExp(r'^MONTANT-\w+-J(\d+)$').firstMatch(category);
  return m == null ? category : 'Défi Montant — Jour ${m.group(1)}';
}

class _AdminAiCouponsScreenState extends State<AdminAiCouponsScreen> {
  static const _path = '/api/admin/ai-coupons';

  static const _freeCats = ['COTE 1,5+', 'COTE 2+', 'COTE 5+'];
  static const _vipCats = ['COTE 1,5+ VIP', 'COTE 2+ VIP', 'COTE 5+ VIP', 'COTE 50+ VIP'];
  static const _allCats = [..._freeCats, ..._vipCats];

  /// Catégories que l'IA doit remplir.
  Set<String> _cats = {..._allCats};

  final _bets = TextEditingController();
  final _instructions = TextEditingController();
  _Phase _phase = _Phase.loading;
  String? _error;
  String? _draftId;
  List<_DraftCoupon> _coupons = [];
  Timer? _poll;
  Timer? _clock;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _clock?.cancel();
    _bets.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final settings = await callServer(_path, {'action': 'settings'});
      _bets.text = (settings['bets'] as String?) ?? '';
      _instructions.text = (settings['instructions'] as String?) ?? '';
      final saved = (settings['categories'] as List?)?.whereType<String>().where(_allCats.contains).toSet();
      if (saved != null && saved.isNotEmpty) _cats = saved;
      final latest = await callServer(_path, {
        'action': 'latest',
        if (widget.montante != null) 'montante': widget.montante!.toJson(),
      });
      _draftId = latest['draftId'] as String?;
      if (_draftId != null && latest['status'] == 'running') {
        _startRunning();
      } else if (_draftId != null && latest['status'] == 'ready') {
        _setCoupons(latest['coupons'], warning: latest['warning'] as String?);
      } else {
        setState(() => _phase = _Phase.idle);
      }
    } on ApiException catch (e) {
      setState(() {
        _phase = _Phase.idle;
        _error = e.message;
      });
    }
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    if (_cats.isEmpty && widget.montante == null) {
      setState(() => _error = 'Choisissez au moins une catégorie.');
      return;
    }
    setState(() {
      _error = null;
      _phase = _Phase.running;
    });
    try {
      final footballKey = await FootballDataApi().getKey();
      final r = await callServer(_path, {
        'action': 'start',
        'footballKey': footballKey,
        'bets': _bets.text,
        'instructions': _instructions.text,
        'categories': [
          for (final c in _allCats)
            if (_cats.contains(c)) c,
        ],
        if (widget.montante != null) 'montante': widget.montante!.toJson(),
      });
      _draftId = r['draftId'] as String?;
      _startRunning();
    } on ApiException catch (e) {
      setState(() {
        _phase = _Phase.idle;
        _error = e.message;
      });
    }
  }

  void _startRunning() {
    _startedAt ??= DateTime.now();
    setState(() => _phase = _Phase.running);
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _check());
  }

  bool _checking = false;

  Future<void> _check() async {
    if (_checking || _draftId == null) return;
    _checking = true;
    try {
      final r = await callServer(_path, {'action': 'check', 'draftId': _draftId}, const Duration(seconds: 70));
      final status = r['status'];
      if (status == 'running') return;
      _stopTimers();
      if (status == 'ready') {
        _setCoupons(r['coupons'], warning: r['warning'] as String?);
      } else {
        setState(() {
          _phase = _Phase.idle;
          _error = (r['error'] as String?) ?? 'La génération a échoué. Relancez.';
        });
      }
    } on ApiException catch (e) {
      // Erreur passagère (réseau) : on réessaie au prochain tour ; erreur de
      // configuration (clé absente…) : on arrête et on l'affiche.
      if (e.status >= 400 && e.status != 504) {
        _stopTimers();
        setState(() {
          _phase = _Phase.idle;
          _error = e.message;
        });
      }
    } finally {
      _checking = false;
    }
  }

  void _stopTimers() {
    _poll?.cancel();
    _clock?.cancel();
    _startedAt = null;
  }

  void _setCoupons(Object? raw, {String? warning}) {
    final list = (raw as List? ?? const [])
        .whereType<Map>()
        .map((c) => _DraftCoupon.fromJson(Map<String, dynamic>.from(c)))
        .where((c) => c.matches.isNotEmpty)
        .toList();
    setState(() {
      _coupons = list;
      _phase = list.isEmpty ? _Phase.idle : _Phase.ready;
      _error = list.isEmpty ? 'Brouillon vide. Relancez la génération.' : warning;
    });
  }

  int get _matchCount => _coupons.fold(0, (n, c) => n + c.matches.length);

  Future<void> _publish() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Publier les pronostics ?'),
        content: Text(
          '$_matchCount pronostics dans ${_coupons.length} catégories seront visibles tout de suite '
          'par les utilisateurs (Gratuit et VIP).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Publier')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _phase = _Phase.publishing);
    try {
      for (final c in _coupons) {
        for (final m in c.matches) {
          await couponsRepository.add(
            category: c.category,
            leagueName: m.league,
            flagEmoji: m.flagEmoji,
            leagueLogo: m.leagueLogo,
            time: m.kickoff,
            homeTeam: m.home,
            awayTeam: m.away,
            homeLogo: m.homeLogo,
            awayLogo: m.awayLogo,
            predictionText: m.prediction,
            odds: m.odds,
            analysis: c.vip ? m.analysis : '',
            confidence: c.vip ? m.confidence : 0,
            alternative: c.vip ? m.alternative : '',
            source: 'ia',
          );
        }
        final code = c.code.text.trim();
        if (code.isNotEmpty && c.bookmaker != null) {
          await couponsRepository.setBookingCode(c.category, c.bookmaker!, code);
        }
      }
      if (_draftId != null) {
        try {
          await callServer(_path, {'action': 'published', 'draftId': _draftId});
        } catch (_) {}
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$_matchCount pronostics publiés !')));
      // Montante : la cote totale revient à l'écran du Défi Montant.
      final total = _coupons.isEmpty ? null : _coupons.first.matches.fold<double>(1, (p, m) => p * m.odds);
      Navigator.of(context).pop(widget.montante == null || total == null ? null : (total * 100).round() / 100);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.ready;
        _error = 'Publication interrompue : $e. Vérifiez « Gérer les coupons » avant de republier.';
      });
    }
  }

  Future<void> _editMatch(_DraftCoupon coupon, _DraftMatch m) async {
    final prediction = TextEditingController(text: m.prediction);
    final odds = TextEditingController(text: m.odds.toString());
    final time = TextEditingController(text: m.kickoff);
    final analysis = TextEditingController(text: m.analysis);
    final alternative = TextEditingController(text: m.alternative);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${m.home} – ${m.away}', style: const TextStyle(fontSize: 16)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: prediction,
                decoration: const InputDecoration(labelText: 'Pari'),
              ),
              TextField(
                controller: odds,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Cote'),
              ),
              TextField(
                controller: time,
                decoration: const InputDecoration(labelText: 'Heure (GMT)'),
              ),
              if (coupon.vip) ...[
                TextField(
                  controller: analysis,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(labelText: 'Analyse VIP'),
                ),
                TextField(
                  controller: alternative,
                  decoration: const InputDecoration(labelText: 'Pari de secours'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (saved == true) {
      setState(() {
        m.prediction = prediction.text.trim();
        m.odds = double.tryParse(odds.text.replaceAll(',', '.')) ?? m.odds;
        m.kickoff = time.text.trim();
        m.analysis = analysis.text.trim();
        m.alternative = alternative.text.trim();
      });
    }
    for (final c in [prediction, odds, time, analysis, alternative]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      appBar: AppBar(
        title: Text(
          widget.montante == null ? 'Pronostics du jour (IA)' : 'Montante — Jour ${widget.montante!.day} (IA)',
          style: AppTextStyles.leagueName.copyWith(fontSize: 17),
        ),
        backgroundColor: AppColors.screenBackground,
        elevation: 0,
        actions: [
          if (_phase == _Phase.ready)
            IconButton(
              tooltip: 'Nouvelle génération',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => setState(() {
                _coupons = [];
                _phase = _Phase.idle;
              }),
            ),
        ],
      ),
      bottomNavigationBar: _phase == _Phase.ready || _phase == _Phase.publishing
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _GradientButton(
                  label: _phase == _Phase.publishing ? null : 'Publier $_matchCount pronostics',
                  icon: Icons.send_rounded,
                  onTap: _phase == _Phase.publishing || _matchCount == 0 ? null : _publish,
                ),
              ),
            )
          : null,
      body: switch (_phase) {
        _Phase.loading => const Center(child: CircularProgressIndicator()),
        _Phase.idle => _form(),
        _Phase.running => _running(),
        _Phase.ready || _Phase.publishing => _draft(),
      },
    );
  }

  Widget _errorBox() => _error == null
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.fail.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: AppColors.fail),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.fail, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );

  Widget _form() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _errorBox(),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF241433), Color(0xFF1A1A2E)],
            ),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFB066)),
                  SizedBox(width: 8),
                  Text(
                    'Agent IA N23',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                "Les matchs du jour, logos et classements viennent de football-data.org. L'IA choisit "
                'les paris parmi votre liste et remplit Gratuit et VIP (VIP avec analyse détaillée). '
                'Vous relisez avant de publier. Cotes estimées : vérifiez-les chez le bookmaker.',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (widget.montante == null) _categoryPicker() else _montanteInfo(widget.montante!),
        const SizedBox(height: 18),
        const Text(
          'PARIS AUTORISÉS (un par ligne)',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textGrey),
        ),
        const SizedBox(height: 8),
        const Text(
          'Corners, cartons, combinés (« 12 + les deux équipes marquent », « V1 + les deux équipes '
          'marquent »…) et « gagne au moins une mi-temps » sont dans la liste : '
          'supprimez une ligne pour l\'interdire, ajoutez-en une pour un nouveau pari.',
          style: TextStyle(fontSize: 12, color: AppColors.textGrey, height: 1.35),
        ),
        const SizedBox(height: 8),
        TextField(controller: _bets, minLines: 8, maxLines: 30, decoration: _input('')),
        const SizedBox(height: 16),
        const Text(
          'CONSIGNES (facultatif)',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textGrey),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _instructions,
          minLines: 3,
          maxLines: 8,
          decoration: _input('Ex. : priorité Ligue des champions et Premier League, éviter les matchs amicaux…'),
        ),
        const SizedBox(height: 22),
        _GradientButton(
          label: widget.montante != null
              ? 'Créer la montante du jour ${widget.montante!.day}'
              : _cats.length == _allCats.length
              ? 'Créer tous les pronostics du jour'
              : 'Créer ${_cats.length} catégorie${_cats.length > 1 ? 's' : ''}',
          icon: Icons.auto_awesome_rounded,
          onTap: _cats.isEmpty && widget.montante == null ? null : _generate,
        ),
      ],
    );
  }

  Widget _montanteInfo(MontanteRequest m) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        'MONTANTE — JOUR ${m.day}\n'
        'Cote visée : ${_fr(m.target)} (jusqu\'à ${_fr(m.target + 0.35)}), 1 ou 2 matchs, '
        'uniquement les paris les plus sûrs, avec analyse et pari de secours.',
        style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4),
      ),
    );
  }

  /// Ce que l'IA doit générer : tout, Gratuit, VIP, ou des catégories précises.
  Widget _categoryPicker() {
    bool only(List<String> l) => _cats.length == l.length && l.every(_cats.contains);
    Widget preset(String label, List<String> l) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: ChoiceChip(
          label: SizedBox(
            width: double.infinity,
            child: Text(label, textAlign: TextAlign.center),
          ),
          selected: only(l),
          showCheckmark: false,
          selectedColor: AppColors.primary,
          labelStyle: TextStyle(fontWeight: FontWeight.w800, color: only(l) ? Colors.white : AppColors.textDark),
          onSelected: (_) => setState(() => _cats = {...l}),
        ),
      ),
    );
    Widget chip(String c) => FilterChip(
      label: Text(c),
      selected: _cats.contains(c),
      selectedColor: (_vipCats.contains(c) ? AppColors.vipTab : AppColors.gratuitTab).withValues(alpha: 0.22),
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      onSelected: (v) => setState(() => v ? _cats.add(c) : _cats.remove(c)),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'QUE FAUT-IL GÉNÉRER ?',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textGrey),
          ),
          const SizedBox(height: 10),
          Row(children: [preset('Tout', _allCats), preset('Gratuit', _freeCats), preset('VIP', _vipCats)]),
          const SizedBox(height: 12),
          const Text('Gratuit', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final c in _freeCats) chip(c)]),
          const SizedBox(height: 10),
          const Text('VIP', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final c in _vipCats) chip(c)]),
        ],
      ),
    );
  }

  InputDecoration _input(String hint) => InputDecoration(
    hintText: hint.isEmpty ? null : hint,
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
  );

  Widget _running() {
    final elapsed = _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);
    final mm = elapsed.inMinutes.toString().padLeft(2, '0');
    final ss = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 56, height: 56, child: CircularProgressIndicator(strokeWidth: 4)),
            const SizedBox(height: 24),
            Text("L'IA prépare les pronostics…", style: AppTextStyles.categoryTitle, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text(
              'Analyse des matchs du jour et des classements.\n'
              'Cela prend en général 1 à 3 minutes. Vous pouvez quitter cet écran : '
              'le brouillon vous attendra.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textGrey, height: 1.4),
            ),
            const SizedBox(height: 16),
            Text('$mm:$ss', style: AppTextStyles.leagueName.copyWith(fontSize: 20)),
          ],
        ),
      ),
    );
  }

  Widget _draft() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _errorBox(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(12)),
          child: const Row(
            children: [
              Icon(Icons.visibility_rounded, color: Color(0xFFE8590C), size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Brouillon : rien n\'est visible par les utilisateurs. Vérifiez matchs, heures et cotes, '
                  'touchez un match pour le modifier, puis publiez.',
                  style: TextStyle(fontSize: 12.5, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final c in _coupons) _couponCard(c),
      ],
    );
  }

  Widget _couponCard(_DraftCoupon c) {
    final total = c.matches.fold<double>(1, (p, m) => p * m.odds);
    final color = c.vip ? AppColors.vipTab : AppColors.gratuitTab;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    c.vip ? 'VIP' : 'GRATUIT',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(_catLabel(c.category), style: AppTextStyles.categoryTitle)),
                Text(
                  'Cote ${total.toStringAsFixed(2)}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
          for (final m in c.matches) _matchTile(c, m),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Code du coupon (facultatif)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.textGrey),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: c.bookmaker,
                  isExpanded: true,
                  decoration: _small('Bookmaker'),
                  items: [for (final b in kBookmakers) DropdownMenuItem(value: b, child: Text(b))],
                  onChanged: (v) => setState(() => c.bookmaker = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: c.code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: _small('Code coupon'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _small(String label) => InputDecoration(
    labelText: label,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    filled: true,
    fillColor: const Color(0xFFF4F5F7),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
  );

  Widget _logo(String url, String name) {
    final fallback = CircleAvatar(
      radius: 13,
      backgroundColor: const Color(0xFFE3E5E8),
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textDark),
      ),
    );
    return url.isEmpty ? fallback : RemoteImage(url: url, size: 26, fallback: fallback);
  }

  Widget _matchTile(_DraftCoupon c, _DraftMatch m) {
    return InkWell(
      onTap: () => _editMatch(c, m),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${m.flagEmoji} ${m.league} • ${m.kickoff.isEmpty ? '--:--' : m.kickoff} GMT',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _logo(m.homeLogo, m.home),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          m.home,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text('vs', style: TextStyle(color: AppColors.textGrey, fontSize: 12)),
                      ),
                      _logo(m.awayLogo, m.away),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          m.away,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3C4),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            m.prediction,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          m.odds.toStringAsFixed(2),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      for (var i = 1; i <= 5; i++)
                        Icon(
                          i <= m.confidence ? Icons.star_rounded : Icons.star_outline_rounded,
                          size: 13,
                          color: const Color(0xFFFFB300),
                        ),
                    ],
                  ),
                  if (c.vip && m.analysis.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      m.analysis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.textDark, height: 1.35),
                    ),
                  ],
                  if (c.vip && m.alternative.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Secours : ${m.alternative}',
                        style: const TextStyle(fontSize: 12, color: AppColors.success, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Retirer ce match',
              icon: const Icon(Icons.close_rounded, color: AppColors.textGrey),
              onPressed: () => setState(() {
                c.matches.remove(m);
                if (c.matches.isEmpty) _coupons.remove(c);
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final String? label;
  final IconData icon;
  final VoidCallback? onTap;

  const _GradientButton({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: onTap == null
                ? const [Color(0xFFBDBDBD), Color(0xFF9E9E9E)]
                : const [Color(0xFFFF8A00), Color(0xFFFF3D57)],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              // heightFactor 1 : la hauteur du contenu, même en bas d'écran.
              heightFactor: 1,
              child: label == null
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          label!,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DraftCoupon {
  final String category;
  final bool vip;
  final List<_DraftMatch> matches;
  final TextEditingController code = TextEditingController();
  String? bookmaker;

  _DraftCoupon(this.category, this.vip, this.matches);

  factory _DraftCoupon.fromJson(Map<String, dynamic> j) => _DraftCoupon(
    (j['category'] as String?) ?? '',
    j['vip'] == true,
    (j['matches'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => _DraftMatch.fromJson(Map<String, dynamic>.from(m)))
        .toList(),
  );
}

class _DraftMatch {
  final String league;
  final String flagEmoji;
  final String leagueLogo;
  final String home;
  final String away;
  final String homeLogo;
  final String awayLogo;
  final int confidence;
  String kickoff;
  String prediction;
  double odds;
  String analysis;
  String alternative;

  _DraftMatch.fromJson(Map<String, dynamic> j)
    : league = (j['league'] as String?) ?? '',
      flagEmoji = (j['flagEmoji'] as String?) ?? '',
      leagueLogo = (j['leagueLogo'] as String?) ?? '',
      home = (j['home'] as String?) ?? '',
      away = (j['away'] as String?) ?? '',
      homeLogo = (j['homeLogo'] as String?) ?? '',
      awayLogo = (j['awayLogo'] as String?) ?? '',
      confidence = (j['confidence'] as num?)?.toInt() ?? 0,
      kickoff = (j['kickoff'] as String?) ?? '',
      prediction = (j['prediction'] as String?) ?? '',
      odds = (j['odds'] as num?)?.toDouble() ?? 1,
      analysis = (j['analysis'] as String?) ?? '',
      alternative = (j['alternative'] as String?) ?? '';
}
