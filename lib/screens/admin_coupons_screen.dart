import 'package:flutter/material.dart';

import '../data/bookmakers.dart';
import '../models/match_model.dart';
import 'admin_challenge_screen.dart';
import '../services/coupons_repository.dart';
import '../services/football_data_api.dart';
import '../services/thesportsdb_api.dart';
import '../services/wikipedia_logos.dart';
import '../theme/app_theme.dart';
import '../widgets/logo_frame.dart';
import '../widgets/remote_image.dart';
import '../widgets/rtl_icons.dart';
import '../widgets/push_once.dart';

/// Paris proposés en un toucher dans le formulaire (mêmes mots que l'agent IA).
const kQuickBets = [
  'Victoire domicile (1)',
  'Match nul (X)',
  'Victoire extérieur (2)',
  'Double chance 1X',
  'Double chance X2',
  'Double chance 12',
  'Plus de 1,5 buts',
  'Plus de 2,5 buts',
  'Moins de 3,5 buts',
  'Les deux équipes marquent',
  'Double chance 12 + les deux équipes marquent',
  'Corners 1re mi-temps : plus de 3,5',
  'Corners 1re mi-temps : plus de 4,5',
  'Corners (match) : plus de 8,5',
  'Corners (match) : plus de 9,5',
  'Cartons : plus de 3,5',
  'Cartons : plus de 4,5',
  'Au moins une équipe marque plus de 1,5 buts',
  'Plus de 1,5 buts + les deux équipes marquent',
  'Plus de 2,5 buts + les deux équipes marquent',
  'Victoire domicile (1) + les deux équipes marquent',
  'Victoire extérieur (2) + les deux équipes marquent',
  "L'équipe à domicile gagne au moins une mi-temps",
  "L'équipe à l'extérieur gagne au moins une mi-temps",
];

/// Admin tool: add coupons to a category, set their result, delete them.
/// Everything is saved in Firestore and shown to all users immediately.
class AdminCouponsScreen extends StatefulWidget {
  /// When [fixedCategory] is set (e.g. one day of the Défi Montant) the
  /// category can't be changed and [title] is shown instead of its raw key.
  final String? fixedCategory;
  final String? title;

  const AdminCouponsScreen({super.key, this.fixedCategory, this.title});

  @override
  State<AdminCouponsScreen> createState() => _AdminCouponsScreenState();
}

class _AdminCouponsScreenState extends State<AdminCouponsScreen> {
  /// The exact menu titles (the stable identifiers used by the menus).
  static const _categories = [
    'COTE 1,5+',
    'COTE 2+',
    'COTE 5+',
    'COTE 1,5+ VIP',
    'COTE 2+ VIP',
    'COTE 5+ VIP',
    'COTE 50+ VIP',
  ];

  late String _category = widget.fixedCategory ?? _categories.first;

  // Booking code of the current slip (facultatif) — shown to users only if set.
  String? _bookmaker;
  final _bookingCode = TextEditingController();
  String? _codeFeedback;
  bool _codeFeedbackIsError = false;

  void _prefillCode() {
    final existing = couponsRepository.bookingCodeFor(_category);
    _bookingCode.text = existing?.code ?? '';
    _bookmaker = (existing != null && kBookmakers.contains(existing.bookmaker)) ? existing.bookmaker : null;
    _codeFeedback = null;
  }

  Future<void> _saveCode() async {
    final code = _bookingCode.text.trim();
    if (_bookmaker == null || code.isEmpty) {
      setState(() {
        _codeFeedbackIsError = true;
        _codeFeedback = 'Choisissez le bookmaker ET saisissez le code.';
      });
      return;
    }
    try {
      await couponsRepository.setBookingCode(_category, _bookmaker!, code);
      if (!mounted) return;
      setState(() {
        _codeFeedbackIsError = false;
        _codeFeedback = 'Code enregistré : il est maintenant visible par les utilisateurs.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _codeFeedbackIsError = true;
        _codeFeedback = 'Refusé : connectez-vous en admin et publiez les règles Firestore.';
      });
    }
  }

  Future<void> _removeCode() async {
    try {
      await couponsRepository.removeBookingCode(_category);
      if (!mounted) return;
      setState(() {
        _bookingCode.clear();
        _bookmaker = null;
        _codeFeedbackIsError = false;
        _codeFeedback = 'Code retiré : plus rien ne s\'affiche aux utilisateurs.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _codeFeedbackIsError = true;
        _codeFeedback = 'Action refusée.';
      });
    }
  }

  final _league = TextEditingController();
  final _flag = TextEditingController();
  final _time = TextEditingController();
  final _home = TextEditingController();
  final _away = TextEditingController();
  final _prediction = TextEditingController();
  final _odds = TextEditingController();
  bool _busy = false;
  String? _error;

  // football-data.org lookup (team crests + competition emblem).
  String _competitionCode = FootballDataApi.freeCompetitions.first.$1;
  FootballCompetition? _competition;
  bool _loadingApi = false;
  String? _apiError;
  // Logo links (https). Filled by the API pickers, or pasted by hand.
  final _leagueLogoCtrl = TextEditingController();
  final _homeLogoCtrl = TextEditingController();
  final _awayLogoCtrl = TextEditingController();
  String? _editingId;

  /// A usable logo link: public https URL, otherwise ''.
  static String _logoUrl(String raw) => ImageLoader.normalize(raw);

  Future<void> _loadCompetition() async {
    setState(() {
      _loadingApi = true;
      _apiError = null;
    });
    try {
      final competition = await footballDataApi.loadCompetition(_competitionCode);
      if (!mounted) return;
      setState(() {
        _competition = competition;
        _league.text = competition.name;
        _leagueLogoCtrl.text = competition.emblem;
      });
    } on FootballApiException catch (e) {
      if (mounted) setState(() => _apiError = e.message);
    } finally {
      if (mounted) setState(() => _loadingApi = false);
    }
  }

  Future<void> _editApiKey() async {
    final controller = TextEditingController(text: await footballDataApi.getKey());
    final sportsDbKey = await theSportsDbApi.getKey();
    final sportsDbController = TextEditingController(text: sportsDbKey == TheSportsDbApi.defaultKey ? '' : sportsDbKey);
    if (!mounted) return;
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clés API des logos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'football-data.org (X-Auth-Token)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: sportsDbController,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'TheSportsDB (facultatif)',
                helperText: 'Vide = clé gratuite publique',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () {
              theSportsDbApi.saveKey(sportsDbController.text);
              Navigator.pop(context, controller.text);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await footballDataApi.saveKey(saved);
      if (mounted) setState(() => _apiError = null);
    }
  }

  Future<void> _pickTeam({required bool home}) async {
    final team = await showModalBottomSheet<FootballTeam>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _TeamPicker(teams: _competition?.teams ?? const []),
    );
    if (team == null) return;
    // Team found on TheSportsDB: also fetch its league logo (if none yet).
    if (team.leagueId.isNotEmpty && _leagueLogoCtrl.text.trim().isEmpty) {
      final logo = await theSportsDbApi.leagueLogo(team.leagueId);
      if (mounted && logo.isNotEmpty) {
        setState(() {
          _leagueLogoCtrl.text = logo;
          if (_league.text.trim().isEmpty) _league.text = team.leagueName;
        });
      }
    }
    if (!mounted) return;
    setState(() {
      if (home) {
        _home.text = team.name;
        _homeLogoCtrl.text = team.crest;
      } else {
        _away.text = team.name;
        _awayLogoCtrl.text = team.crest;
      }
    });
  }

  @override
  void dispose() {
    for (final c in [
      _league,
      _flag,
      _time,
      _home,
      _away,
      _prediction,
      _odds,
      _bookingCode,
      _leagueLogoCtrl,
      _homeLogoCtrl,
      _awayLogoCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startEdit(MatchModel m) {
    setState(() {
      _editingId = m.id;
      _league.text = m.leagueName;
      _flag.text = m.flagEmoji;
      _time.text = m.time;
      _home.text = m.homeTeam.name;
      _away.text = m.awayTeam.name;
      _prediction.text = m.prediction.labelKey;
      _odds.text = '${m.prediction.odds}';
      _leagueLogoCtrl.text = m.leagueLogoUrl;
      _homeLogoCtrl.text = m.homeTeam.logoUrl;
      _awayLogoCtrl.text = m.awayTeam.logoUrl;
      _error = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingId = null;
      for (final c in [_home, _away, _prediction, _odds, _time]) {
        c.clear();
      }
      _homeLogoCtrl.clear();
      _awayLogoCtrl.clear();
    });
  }

  Future<void> _add() async {
    final odds = double.tryParse(_odds.text.trim().replaceAll(',', '.'));
    if (_league.text.trim().isEmpty) {
      setState(
        () => _error =
            "Écrivez le nom du championnat (il s'affiche sur chaque pronostic). Vous pouvez aussi ajouter son logo.",
      );
      return;
    }
    if (_home.text.trim().isEmpty ||
        _away.text.trim().isEmpty ||
        _prediction.text.trim().isEmpty ||
        odds == null ||
        odds <= 1) {
      setState(() => _error = 'Remplissez les deux équipes, le pronostic et une cote valide (ex: 1.85).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final isEdit = _editingId != null;
      final save = isEdit
          ? (({
              required String category,
              required String leagueName,
              required String flagEmoji,
              required String time,
              required String homeTeam,
              required String awayTeam,
              required String predictionText,
              required double odds,
              String leagueLogo = '',
              String homeLogo = '',
              String awayLogo = '',
            }) => couponsRepository.update(
              _editingId!,
              category: category,
              leagueName: leagueName,
              flagEmoji: flagEmoji,
              time: time,
              homeTeam: homeTeam,
              awayTeam: awayTeam,
              predictionText: predictionText,
              odds: odds,
              leagueLogo: leagueLogo,
              homeLogo: homeLogo,
              awayLogo: awayLogo,
            ))
          : couponsRepository.add;
      await save(
        category: _category,
        leagueName: _league.text.trim(),
        flagEmoji: _flag.text.trim(),
        time: _time.text.trim(),
        homeTeam: _home.text.trim(),
        awayTeam: _away.text.trim(),
        predictionText: _prediction.text.trim(),
        odds: odds,
        leagueLogo: _logoUrl(_leagueLogoCtrl.text),
        homeLogo: _logoUrl(_homeLogoCtrl.text),
        awayLogo: _logoUrl(_awayLogoCtrl.text),
      );
      for (final c in [_home, _away, _prediction, _odds, _time]) {
        c.clear();
      }
      _homeLogoCtrl.clear();
      _awayLogoCtrl.clear();
      _editingId = null;
    } catch (_) {
      setState(
        () => _error = "Refusé : vérifiez que vous êtes connecté en admin et que les règles Firestore sont publiées.",
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setResult(MatchModel match, MatchResultStatus status) async {
    var result = '';
    if (status != MatchResultStatus.pending) {
      final typed = await _askResult(match);
      if (typed == null) return;
      result = typed;
    }
    try {
      await couponsRepository.setResult(match.id, status, result);
    } catch (_) {
      _snack('Action refusée.');
    }
  }

  /// Free text: letters or numbers (e.g. "2-0", "Victoire de PSG", "3 buts").
  Future<String?> _askResult(MatchModel match) {
    final ctrl = TextEditingController(text: match.resultLabel);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Résultat du pronostic'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${match.homeTeam.name} - ${match.awayTeam.name}\n${match.prediction.labelKey}',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Résultat (facultatif)',
                hintText: 'ex : 2-0  ou  Victoire de PSG',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('Valider')),
        ],
      ),
    );
  }

  Future<void> _purgeOld() async {
    try {
      final n = await couponsRepository.purgeOldHistory();
      _snack(
        n == 0
            ? 'Aucun coupon terminé de plus de ${CouponsRepository.historyDays} jours.'
            : '$n coupon(s) supprimé(s).',
      );
    } catch (_) {
      _snack('Action refusée.');
    }
  }

  Future<void> _delete(MatchModel match) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce coupon ?'),
        content: Text('${match.homeTeam.name} - ${match.awayTeam.name}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer', style: TextStyle(color: AppColors.fail)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await couponsRepository.remove(match.id);
    } catch (_) {
      _snack('Action refusée.');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// A logo link field with a live preview, framed like in the app.
  final Set<TextEditingController> _wikiBusy = {};

  /// Cherche le logo sur Wikipédia à partir du nom saisi.
  Future<void> _wikiSearch(TextEditingController target, String name, bool league) async {
    if (name.trim().isEmpty) {
      _snack(league ? "Écrivez d'abord le nom du championnat." : "Écrivez d'abord le nom de l'équipe.");
      return;
    }
    setState(() => _wikiBusy.add(target));
    final url = await WikipediaLogos.find(name, league: league);
    if (!mounted) return;
    setState(() {
      _wikiBusy.remove(target);
      if (url.isNotEmpty) target.text = url;
    });
    if (url.isEmpty) _snack('Aucun logo trouvé sur Wikipédia pour « ${name.trim()} ».');
  }

  Widget _logoLinkField(
    TextEditingController c,
    String label, {
    TextEditingController? nameField,
    bool league = false,
  }) {
    final valid = _logoUrl(c.text).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: valid
                  ? LogoFrame(
                      url: _logoUrl(c.text),
                      size: 48,
                      fallback: const Icon(Icons.broken_image_outlined, color: AppColors.textGrey),
                    )
                  : const Icon(Icons.image_outlined, color: AppColors.textGrey),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: c,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: label,
                  helperText: c.text.trim().isEmpty || valid ? null : "Ce texte n'est pas un lien d'image.",
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: c.text.isEmpty
                      ? null
                      : IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(c.clear)),
                ),
              ),
            ),
            if (nameField != null)
              IconButton(
                tooltip: 'Chercher le logo sur Wikipédia',
                onPressed: _wikiBusy.contains(c) ? null : () => _wikiSearch(c, nameField.text, league),
                icon: _wikiBusy.contains(c)
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text(
                        'W',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, fontFamily: 'serif'),
                      ),
              ),
          ],
        ),
        if (valid) _logoStatus(_logoUrl(c.text)),
      ],
    );
  }

  /// Tells the admin whether a logo link works, and if not, why.
  Widget _logoStatus(String url) {
    return Padding(
      padding: const EdgeInsets.only(left: 56, top: 4),
      child: FutureBuilder<LoadedImage>(
        key: ValueKey(url),
        future: ImageLoader.load(url),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text('${snapshot.error}', style: const TextStyle(color: AppColors.fail, fontSize: 12));
          }
          if (!snapshot.hasData) {
            return Text(
              'Vérification du lien…',
              style: AppTextStyles.chip.copyWith(color: AppColors.textGrey, fontSize: 12),
            );
          }
          return const Text(
            'Logo valide ✓',
            style: TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w600),
          );
        },
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {TextInputType? type, int? maxLength, Widget? suffix}) {
    return TextField(
      controller: c,
      keyboardType: type,
      enabled: !_busy,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        counterText: '',
        suffixIcon: suffix,
      ),
      maxLength: maxLength,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBackground,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: couponsRepository,
          builder: (context, _) {
            final matches = couponsRepository.allFor(_category);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(backIconFor(context), size: 24),
                      color: AppColors.textDark,
                    ),
                    Expanded(
                      child: Text(
                        widget.title ?? 'COUPONS',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.screenTitle,
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 12),
                if (widget.fixedCategory == null) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.trending_up_rounded),
                      title: const Text('Gérer le DÉFI MONTANT'),
                      subtitle: const Text('Mise, cote, objectif et résultats par jour'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => pushOnce(context, MaterialPageRoute(builder: (_) => const AdminChallengeScreen())),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Catégorie',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [for (final c in _categories) DropdownMenuItem(value: c, child: Text(c))],
                    onChanged: (c) => setState(() {
                      _category = c ?? _category;
                      _prefillCode();
                    }),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: cardDecoration(radius: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Code du coupon (facultatif)', style: AppTextStyles.leagueName.copyWith(fontSize: 14)),
                      const SizedBox(height: 4),
                      Text(
                        couponsRepository.bookingCodeFor(_category) == null
                            ? "Aucun code : rien ne s'affiche aux utilisateurs."
                            : 'Affiché actuellement : '
                                  '${couponsRepository.bookingCodeFor(_category)!.bookmaker} • '
                                  '${couponsRepository.bookingCodeFor(_category)!.code}',
                        style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        key: ValueKey('bk-$_category-$_bookmaker'),
                        initialValue: _bookmaker,
                        isExpanded: true,
                        hint: const Text('Choisir le bookmaker'),
                        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        items: [for (final b in kBookmakers) DropdownMenuItem(value: b, child: Text(b))],
                        onChanged: (b) => setState(() => _bookmaker = b),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _bookingCode,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Code du coupon',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (_codeFeedback != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _codeFeedback!,
                          style: TextStyle(
                            color: _codeFeedbackIsError ? AppColors.fail : AppColors.success,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(onPressed: _saveCode, child: const Text('Enregistrer le code')),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(onPressed: _removeCode, child: const Text('Retirer')),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: cardDecoration(radius: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Logos (football-data.org + TheSportsDB)',
                              style: AppTextStyles.leagueName.copyWith(fontSize: 14),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Clé API',
                            onPressed: _editApiKey,
                            icon: const Icon(Icons.vpn_key_outlined, size: 20),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _competitionCode,
                              isExpanded: true,
                              decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                              items: [
                                for (final (code, name) in FootballDataApi.freeCompetitions)
                                  DropdownMenuItem(value: code, child: Text(name)),
                              ],
                              onChanged: (c) => setState(() => _competitionCode = c ?? _competitionCode),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: _loadingApi ? null : _loadCompetition,
                            child: _loadingApi
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Charger'),
                          ),
                        ],
                      ),
                      if (_apiError != null) ...[
                        const SizedBox(height: 6),
                        Text(_apiError!, style: const TextStyle(color: AppColors.fail, fontSize: 12)),
                      ],
                      if (_competition != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${_competition!.teams.length} équipes chargées. Utilisez la '
                          'loupe à côté des équipes pour insérer leur logo (recherche aussi sur TheSportsDB).',
                          style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('Ajouter un coupon', style: AppTextStyles.leagueName.copyWith(fontSize: 15)),
                const SizedBox(height: 10),
                _field(_league, 'Compétition'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _field(_flag, 'Drapeau (emoji)', maxLength: 4)),
                    const SizedBox(width: 8),
                    Expanded(child: _field(_time, 'Heure (ex: 20:45)', type: TextInputType.datetime, maxLength: 5)),
                  ],
                ),
                const SizedBox(height: 8),
                _logoLinkField(_leagueLogoCtrl, 'Logo du championnat (lien https)', nameField: _league, league: true),
                const SizedBox(height: 12),
                _field(
                  _home,
                  'Équipe domicile',
                  suffix: IconButton(
                    icon: const Icon(Icons.search_rounded, size: 20),
                    onPressed: () => _pickTeam(home: true),
                  ),
                ),
                const SizedBox(height: 8),
                _logoLinkField(_homeLogoCtrl, 'Logo domicile (lien https)', nameField: _home),
                const SizedBox(height: 12),
                _field(
                  _away,
                  'Équipe extérieur',
                  suffix: IconButton(
                    icon: const Icon(Icons.search_rounded, size: 20),
                    onPressed: () => _pickTeam(home: false),
                  ),
                ),
                const SizedBox(height: 8),
                _logoLinkField(_awayLogoCtrl, 'Logo extérieur (lien https)', nameField: _away),
                const SizedBox(height: 12),
                _field(_prediction, 'Pronostic (ex: Plus de 1.5 buts)'),
                const SizedBox(height: 6),
                Text(
                  'Touchez un pari pour le remplir :',
                  style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in kQuickBets)
                      ActionChip(
                        label: Text(b, style: const TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _prediction.text = b),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _field(_odds, 'Cote (ex: 1.85)', type: const TextInputType.numberWithOptions(decimal: true)),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: AppColors.fail)),
                ],
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(_editingId == null ? 'Ajouter le coupon' : 'Enregistrer les modifications'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
                if (_editingId != null)
                  TextButton(onPressed: _cancelEdit, child: const Text('Annuler la modification')),
                const SizedBox(height: 24),
                Text(
                  'Coupons de « ${widget.title ?? _category} » (${matches.length})',
                  style: AppTextStyles.leagueName.copyWith(fontSize: 15),
                ),
                Text(
                  "L'historique n'est montré aux utilisateurs que pendant ${CouponsRepository.historyDays} jours.",
                  style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _purgeOld,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text("Supprimer l'historique de plus de 30 jours"),
                  ),
                ),
                const SizedBox(height: 8),
                if (matches.isEmpty)
                  Text(
                    'Aucun coupon dans cette catégorie.',
                    style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                  ),
                for (final match in matches)
                  _CouponTile(
                    match: match,
                    onEdit: () => _startEdit(match),
                    onResult: (status) => _setResult(match, status),
                    onDelete: () => _delete(match),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Searchable list of the teams of the loaded competition, with their crests.
class _TeamPicker extends StatefulWidget {
  final List<FootballTeam> teams;

  const _TeamPicker({required this.teams});

  @override
  State<_TeamPicker> createState() => _TeamPickerState();
}

class _TeamPickerState extends State<_TeamPicker> {
  String _query = '';
  List<FootballTeam>? _online;
  bool _searching = false;
  String? _onlineError;

  Future<void> _searchOnline() async {
    final q = _query.trim();
    if (q.length < 3) return;
    setState(() {
      _searching = true;
      _onlineError = null;
    });
    try {
      final found = await theSportsDbApi.searchTeams(q);
      if (mounted) {
        setState(() {
          _online = found;
          if (found.isEmpty) _onlineError = 'Aucune équipe trouvée.';
        });
      }
    } on FootballApiException catch (e) {
      if (mounted) setState(() => _onlineError = e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teams = _online ?? widget.teams.where((t) => t.name.toLowerCase().contains(_query.toLowerCase())).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() {
                  _query = v;
                  _online = null;
                  _onlineError = null;
                }),
                onSubmitted: (_) => _searchOnline(),
                decoration: const InputDecoration(
                  hintText: 'Rechercher une équipe',
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            if (_online == null)
              ListTile(
                dense: true,
                leading: _searching
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.public_rounded),
                title: Text(
                  _query.trim().length < 3
                      ? 'Tapez 3 lettres pour chercher sur TheSportsDB'
                      : 'Chercher « ${_query.trim()} » sur TheSportsDB',
                ),
                onTap: _query.trim().length < 3 || _searching ? null : _searchOnline,
              ),
            if (_onlineError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(_onlineError!, style: const TextStyle(color: AppColors.fail)),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: teams.length,
                itemBuilder: (context, i) {
                  final team = teams[i];
                  return ListTile(
                    leading: team.crest.isEmpty
                        ? const SizedBox(width: 32, height: 32)
                        : RemoteImage(url: team.crest, size: 32, fallback: const SizedBox(width: 32, height: 32)),
                    title: Text(team.name),
                    subtitle: team.leagueName.isEmpty ? null : Text(team.leagueName),
                    onTap: () => Navigator.pop(context, team),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CouponTile extends StatelessWidget {
  final MatchModel match;
  final void Function(MatchResultStatus) onResult;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _CouponTile({required this.match, required this.onResult, required this.onDelete, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (match.status) {
      MatchResultStatus.win => ('Gagné', AppColors.success),
      MatchResultStatus.loss => ('Perdu', AppColors.fail),
      MatchResultStatus.pending => ('En attente', AppColors.textGrey),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: cardDecoration(radius: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${match.homeTeam.name} - ${match.awayTeam.name}',
                  style: AppTextStyles.categoryTitle.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${match.prediction.label} @ ${match.prediction.oddsLabel}'
                  '${(match.status == MatchResultStatus.pending || match.resultLabel.isEmpty) ? '' : '  •  ${match.resultLabel}'}',
                  style: AppTextStyles.chip.copyWith(color: AppColors.textGrey),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Supprimer ce coupon',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.fail),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'win':
                  onResult(MatchResultStatus.win);
                case 'loss':
                  onResult(MatchResultStatus.loss);
                case 'pending':
                  onResult(MatchResultStatus.pending);
                case 'edit':
                  onEdit();
                case 'delete':
                  onDelete();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Modifier')),
              PopupMenuItem(value: 'win', child: Text('Marquer gagné')),
              PopupMenuItem(value: 'loss', child: Text('Marquer perdu')),
              PopupMenuItem(value: 'pending', child: Text('Remettre en attente')),
              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
            ],
          ),
        ],
      ),
    );
  }
}
