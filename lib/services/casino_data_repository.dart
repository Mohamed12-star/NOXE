import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../casino_math/apple_engine.dart';
import '../casino_math/crash_engine.dart';
import '../casino_math/game_catalog.dart';
import '../casino_math/hypotheses.dart';
import '../casino_math/mines_engine.dart';
import '../casino_math/odds_engine.dart';
import '../casino_math/value_status.dart';
import '../casino_math/version.dart';
import '../widgets/category_art.dart' show assetSlug;

/// Type de moteur mathématique d'un jeu. `odds` couvre les jeux à tirage
/// unique (Dice, Coinflip, Double, Thimbles) ; le type exact est [OddsKind].
enum CasinoEngine { none, crash, apple, mines, odds }

/// D'où vient le RTP utilisé par le moteur.
enum RtpOrigin {
  /// Saisi par l'admin d'après la fiche du jeu chez ce bookmaker.
  admin,

  /// Page officielle de l'éditeur (version de référence du jeu).
  publisher,

  /// Aucune source : hypothèse de départ de 97 %, à remplacer.
  assumption,

  /// Estimé statistiquement sur les parties observées (intervalle de confiance).
  estimated,
}

extension RtpOriginStatus on RtpOrigin {
  ValueStatus get status => switch (this) {
        RtpOrigin.admin || RtpOrigin.publisher => ValueStatus.official,
        RtpOrigin.estimated => ValueStatus.estimated,
        RtpOrigin.assumption => ValueStatus.hypothesis,
      };
}

/// Règles provisoires adaptées au moteur choisi (l'admin peut changer de moteur).
RulesHypothesis hypothesisForEngine(GameSheet sheet, CasinoEngine engine, OddsKind kind, double rtp) {
  final mechanic = switch (engine) {
    CasinoEngine.apple => GameMechanic.rowGrid,
    CasinoEngine.mines => GameMechanic.mines,
    CasinoEngine.crash => GameMechanic.crash,
    CasinoEngine.none => GameMechanic.none,
    CasinoEngine.odds => switch (kind) {
        OddsKind.dice => GameMechanic.dice,
        OddsKind.coinflip => GameMechanic.coinflip,
        OddsKind.colors => GameMechanic.colors,
        OddsKind.thimbles => GameMechanic.thimbles,
        OddsKind.custom => GameMechanic.custom,
      },
  };
  final s = mechanic == sheet.mechanic
      ? sheet
      : GameSheet(
          slug: sheet.slug,
          name: sheet.name,
          mechanic: mechanic,
          mechanicConfirmed: sheet.mechanicConfirmed,
          officialGridSides: sheet.officialGridSides,
          officialMultipliers: sheet.officialMultipliers,
        );
  return defaultRulesFor(s, rtp);
}

/// Identifiant stable d'un jeu chez un bookmaker (ex. « 1xbet_aviator ») :
/// les données d'un même jeu sont séparées par bookmaker.
String casinoGameKey(String bookmaker, String game) => '${assetSlug(bookmaker)}_${assetSlug(game)}';

/// Fiche technique du catalogue central pour un nom de jeu.
GameSheet sheetForGame(String gameName) => sheetFor(assetSlug(gameName), gameName);

CasinoEngine engineForMechanic(GameMechanic m) => switch (m) {
      GameMechanic.crash => CasinoEngine.crash,
      GameMechanic.rowGrid => CasinoEngine.apple,
      GameMechanic.mines => CasinoEngine.mines,
      GameMechanic.dice || GameMechanic.coinflip || GameMechanic.colors || GameMechanic.thimbles || GameMechanic.custom =>
        CasinoEngine.odds,
      GameMechanic.none => CasinoEngine.none,
    };

OddsKind oddsKindForMechanic(GameMechanic m) => switch (m) {
      GameMechanic.coinflip => OddsKind.coinflip,
      GameMechanic.colors => OddsKind.colors,
      GameMechanic.thimbles => OddsKind.thimbles,
      GameMechanic.custom => OddsKind.custom,
      _ => OddsKind.dice,
    };

CasinoEngine defaultEngineFor(String gameName) => engineForMechanic(sheetForGame(gameName).mechanic);

const defaultCrashTargets = [1.2, 1.5, 2.0, 3.0, 5.0, 10.0, 20.0, 50.0];

/// Hypothèse de départ quand aucun RTP n'est vérifié.
const assumedRtp = 0.97;

/// Réglages mathématiques d'un jeu (Firestore `casino_games/{clé}`).
class CasinoGameSettings {
  final CasinoEngine engine;
  final double rtp;
  final RtpOrigin rtpOrigin;
  final List<double> targets;
  final double mainTarget;

  /// Règles de la grille (Apple of Fortune, Towers) : vide tant que l'admin ne les a pas saisies.
  final List<AppleRow> rows;
  final bool logistic, markov, monteCarlo;

  /// Multiplicateur maximal officiel du jeu Crash (null : inconnu).
  final double? maxMultiplier;

  /// Mines : nombre de cases de la grille et de mines analysées.
  final int cells, mines;

  /// Jeux à tirage unique : type, nombre de gobelets, roue (Double).
  final OddsKind oddsKind;
  final int cups;
  final List<ColorSlot> colors;

  /// Paris personnalisés (Penalty, Go Goal…).
  final List<OddsBet> customBets;

  /// Statut des règles utilisées (grille, roue, paris…) et leur justification.
  final ValueStatus rulesStatus;
  final String rulesNote;

  /// Proposer aux membres une cote calculée sur des règles en HYPOTHÈSE ?
  final bool hypothesesForMembers;

  /// Le moteur est-il proposé aux membres ?
  final bool enabled;

  /// Réglages enregistrés par l'admin (sinon : valeurs par défaut du catalogue).
  final bool configured;

  /// Laboratoire : nombre de lancements, de parties simulées, dernière durée.
  final int labRuns, labSimulations;
  final int? lastLabMs;

  const CasinoGameSettings({
    required this.engine,
    this.rtp = assumedRtp,
    this.rtpOrigin = RtpOrigin.assumption,
    this.targets = defaultCrashTargets,
    this.mainTarget = 2,
    this.rows = const [],
    this.logistic = true,
    this.markov = true,
    this.monteCarlo = true,
    this.enabled = true,
    this.maxMultiplier,
    this.cells = 25,
    this.mines = 3,
    this.oddsKind = OddsKind.dice,
    this.cups = 3,
    this.colors = const [],
    this.customBets = const [],
    this.rulesStatus = ValueStatus.unknown,
    this.rulesNote = '',
    this.hypothesesForMembers = true,
    this.configured = false,
    this.labRuns = 0,
    this.labSimulations = 0,
    this.lastLabMs,
  });

  /// Valeurs par défaut d'un jeu : moteur, RTP et maximum du catalogue
  /// s'ils sont vérifiés, sinon l'hypothèse de 97 % signalée comme telle.
  factory CasinoGameSettings.defaults(String gameName) {
    final sheet = sheetForGame(gameName);
    final rtp = sheet.rtpVerified ? sheet.rtp! : (sheet.estimatedRtp ?? assumedRtp);
    final h = defaultRulesFor(sheet, rtp);
    return CasinoGameSettings(
      engine: engineForMechanic(sheet.mechanic),
      rtp: rtp,
      rtpOrigin: sheet.rtpVerified
          ? RtpOrigin.publisher
          : (sheet.estimatedRtp != null ? RtpOrigin.estimated : RtpOrigin.assumption),
      maxMultiplier: sheet.maxVerified ? sheet.maxMultiplier : null,
      oddsKind: oddsKindForMechanic(sheet.mechanic),
      rows: h.rows,
      colors: h.colors,
      customBets: h.bets,
      cups: h.cups,
      cells: h.cells,
      mines: h.mines,
      rulesStatus: h.status,
      rulesNote: h.justification,
    );
  }

  ValueStatus get rtpStatus => rtpOrigin.status;

  /// Statut du multiplicateur maximal.
  ValueStatus get maxStatus => maxMultiplier == null ? ValueStatus.unknown : ValueStatus.official;

  /// Les règles déterminent-elles directement la cote proposée ? (grille,
  /// roue, paris, gobelets). Pour Crash, Dice, Coinflip et Mines, la cote ne
  /// dépend que de la loi du jeu et du RTP.
  bool get rulesAffectCote =>
      engine == CasinoEngine.apple ||
      (engine == CasinoEngine.odds &&
          (oddsKind == OddsKind.colors || oddsKind == OddsKind.custom || oddsKind == OddsKind.thimbles));

  /// L'analyse peut-elle être montrée aux membres ?
  bool get availableToMembers =>
      enabled &&
      rulesReady &&
      (!rulesAffectCote ||
          hypothesesForMembers ||
          (rulesStatus != ValueStatus.hypothesis && rulesStatus != ValueStatus.unknown));

  MinesConfig get minesConfig => MinesConfig(cells: cells, mines: mines, rtp: rtp);

  OddsConfig get oddsConfig =>
      OddsConfig(kind: oddsKind, rtp: rtp, cups: cups, colors: colors, customBets: customBets);

  CrashConfig get crashConfig => CrashConfig(
        rtp: rtp,
        targets: targets,
        mainTarget: mainTarget,
        logisticEnabled: logistic,
        markovEnabled: markov,
        monteCarloEnabled: monteCarlo,
      );

  /// Les règles nécessaires au moteur sont-elles renseignées ?
  bool get rulesReady => switch (engine) {
        CasinoEngine.apple => rows.isNotEmpty,
        CasinoEngine.mines => minesConfig.valid,
        CasinoEngine.odds => oddsConfig.ready,
        CasinoEngine.crash => true,
        CasinoEngine.none => false,
      };

  factory CasinoGameSettings.fromJson(Map<String, dynamic>? j, String gameName) {
    final d = CasinoGameSettings.defaults(gameName);
    if (j == null) return d;
    final configured = j['engine'] != null;
    final engine = CasinoEngine.values.asNameMap()[j['engine']] ?? d.engine;
    final targets = (j['targets'] as List?)?.whereType<num>().map((v) => v.toDouble()).where((v) => v > 1).toList();
    final savedRtp = (j['rtp'] as num?)?.toDouble();
    final rtp = (savedRtp ?? d.rtp).clamp(0.5, 0.999).toDouble();
    final kind = OddsKind.values.asNameMap()[j['oddsKind']] ?? d.oddsKind;
    final h = hypothesisForEngine(sheetForGame(gameName), engine, kind, rtp);
    final rows = (j['rows'] as List? ?? const [])
        .whereType<Map>()
        .map((r) => AppleRow.fromJson(Map<String, dynamic>.from(r)))
        .where((r) => r.valid)
        .toList();
    final colors = (j['colors'] as List? ?? const [])
        .whereType<Map>()
        .map((c) => ColorSlot.fromJson(Map<String, dynamic>.from(c)))
        .where((c) => c.valid)
        .toList();
    final bets = (j['customBets'] as List? ?? const [])
        .whereType<Map>()
        .map((b) => OddsBet.fromJson(Map<String, dynamic>.from(b)))
        .where((b) => b.valid)
        .toList();
    // Règles manquantes : remplacées par l'hypothèse N23, signalée comme telle.
    final usesHypothesis = switch (engine) {
      CasinoEngine.apple => rows.isEmpty,
      CasinoEngine.odds => (kind == OddsKind.colors && colors.isEmpty) || (kind == OddsKind.custom && bets.isEmpty),
      _ => false,
    };
    final savedStatus = ValueStatus.values.asNameMap()[j['rulesStatus']];
    final rulesStatus = usesHypothesis
        ? h.status
        : savedStatus ??
            ((engine == CasinoEngine.apple ||
                    (engine == CasinoEngine.odds && (kind == OddsKind.colors || kind == OddsKind.custom)))
                ? ValueStatus.official // règles recopiées du jeu par l'admin (avant la v3.2)
                : h.status);
    return CasinoGameSettings(
      engine: engine,
      rtp: rtp,
      rtpOrigin: RtpOrigin.values.asNameMap()[j['rtpOrigin']] ?? (savedRtp != null ? RtpOrigin.admin : d.rtpOrigin),
      targets: (targets == null || targets.isEmpty) ? defaultCrashTargets : (targets..sort()),
      mainTarget: (j['mainTarget'] as num?)?.toDouble() ?? 2,
      rows: rows.isEmpty ? h.rows : rows,
      logistic: j['logistic'] as bool? ?? true,
      markov: j['markov'] as bool? ?? true,
      monteCarlo: j['monteCarlo'] as bool? ?? true,
      enabled: j['enabled'] as bool? ?? true,
      maxMultiplier: (j['maxMultiplier'] as num?)?.toDouble() ?? (configured ? null : d.maxMultiplier),
      cells: (j['cells'] as num?)?.toInt() ?? 25,
      mines: (j['mines'] as num?)?.toInt() ?? 3,
      oddsKind: kind,
      cups: (j['cups'] as num?)?.toInt() ?? h.cups,
      colors: colors.isEmpty ? h.colors : colors,
      customBets: bets.isEmpty ? h.bets : bets,
      rulesStatus: rulesStatus,
      rulesNote: usesHypothesis || savedStatus == null ? h.justification : (j['rulesNote'] as String? ?? ''),
      hypothesesForMembers: j['hypothesesForMembers'] as bool? ?? true,
      configured: configured,
      labRuns: (j['labRuns'] as num?)?.toInt() ?? 0,
      labSimulations: (j['labSimulations'] as num?)?.toInt() ?? 0,
      lastLabMs: (j['lastLabMs'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'engine': engine.name,
        'rtp': rtp,
        'rtpOrigin': rtpOrigin.name,
        'targets': targets,
        'mainTarget': mainTarget,
        'rows': rows.map((r) => r.toJson()).toList(),
        'logistic': logistic,
        'markov': markov,
        'monteCarlo': monteCarlo,
        'enabled': enabled,
        'maxMultiplier': maxMultiplier,
        'cells': cells,
        'mines': mines,
        'oddsKind': oddsKind.name,
        'cups': cups,
        'colors': colors.map((c) => c.toJson()).toList(),
        'customBets': customBets.map((b) => b.toJson()).toList(),
        'rulesStatus': rulesStatus.name,
        'rulesNote': rulesNote,
        'hypothesesForMembers': hypothesesForMembers,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Une partie observée (multiplicateur Crash, ou rangée + cases perdantes).
class CasinoRound {
  final String id;
  final DateTime at;
  final double? multiplier;
  final int? row;
  final List<int> losing;

  const CasinoRound({required this.id, required this.at, this.multiplier, this.row, this.losing = const []});

  factory CasinoRound.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return CasinoRound(
      id: d.id,
      at: (j['at'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
      multiplier: (j['v'] as num?)?.toDouble(),
      row: (j['row'] as num?)?.toInt(),
      losing: (j['losing'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).toList(),
    );
  }
}

/// Une analyse lancée par un membre (historique et suivi des performances).
class CasinoAnalysisLog {
  final String id, uid, game, gameName, bookmaker, engine, algorithm;
  final DateTime createdAt;
  final int rounds;

  /// Probabilité annoncée pour la cible principale et cette cible.
  final double probability, target;
  final bool modelBeatsBaseline;
  final double? modelSkill;

  const CasinoAnalysisLog({
    required this.id,
    required this.uid,
    required this.game,
    required this.gameName,
    required this.bookmaker,
    required this.engine,
    required this.algorithm,
    required this.createdAt,
    required this.rounds,
    required this.probability,
    required this.target,
    required this.modelBeatsBaseline,
    required this.modelSkill,
  });

  factory CasinoAnalysisLog.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return CasinoAnalysisLog(
      id: d.id,
      uid: (j['uid'] as String?) ?? '',
      game: (j['game'] as String?) ?? '',
      gameName: (j['gameName'] as String?) ?? '',
      bookmaker: (j['bookmaker'] as String?) ?? '',
      engine: (j['engine'] as String?) ?? '',
      algorithm: (j['algorithm'] as String?) ?? '',
      createdAt: (j['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      rounds: (j['rounds'] as num?)?.toInt() ?? 0,
      probability: (j['probability'] as num?)?.toDouble() ?? double.nan,
      target: (j['target'] as num?)?.toDouble() ?? 0,
      modelBeatsBaseline: j['modelBeatsBaseline'] as bool? ?? false,
      modelSkill: (j['modelSkill'] as num?)?.toDouble(),
    );
  }
}

/// Résultat de la lecture d'un texte collé ou importé.
class ParsedRounds<T> {
  final List<T> values;
  final List<String> rejected;
  const ParsedRounds(this.values, this.rejected);
}

/// Lit des multiplicateurs : un par ligne ou séparés par espaces, « ; » ou
/// tabulations. Accepte « 2.15 », « 2,15 », « 2.15x ». Refuse < 1,00.
/// Pour un CSV, seule la DERNIÈRE colonne de chaque ligne est lue.
ParsedRounds<double> parseMultipliers(String text) {
  final values = <double>[], rejected = <String>[];
  for (final rawLine in text.split(RegExp(r'\r?\n'))) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    // CSV « date;multiplicateur » ou « date,multiplicateur » avec plusieurs champs.
    if (RegExp(r'[;\t]').hasMatch(line) && RegExp(r'[a-zA-Z/:-]').hasMatch(line)) {
      line = line.split(RegExp(r'[;\t]')).last.trim();
    }
    for (final token in line.split(RegExp(r'[\s;|]+'))) {
      final t = token.trim().replaceAll(RegExp(r'[xX×]$'), '').replaceAll(',', '.');
      if (t.isEmpty) continue;
      final v = double.tryParse(t);
      if (v == null || !v.isFinite || v < 1 || v > 1e6) {
        if (!RegExp(r'^[a-zA-Z_]+$').hasMatch(t)) rejected.add(token);
        continue;
      }
      values.add(v);
    }
  }
  return ParsedRounds(values, rejected);
}

/// Lit des observations Apple of Fortune : une par ligne, « rangée : cases »,
/// ex. « 3 : 2 4 » = à la rangée 3, les cases 2 et 4 étaient perdantes.
ParsedRounds<AppleObservation> parseAppleObservations(String text, List<AppleRow> rows) {
  final values = <AppleObservation>[], rejected = <String>[];
  for (final rawLine in text.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final parts = line.split(RegExp(r'[:=]'));
    final row = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
    final cells = parts.length == 2
        ? parts[1].split(RegExp(r'[\s,;]+')).where((t) => t.isNotEmpty).map(int.tryParse).toList()
        : const <int?>[];
    final ok =
        row != null &&
        row >= 1 &&
        row <= rows.length &&
        cells.isNotEmpty &&
        cells.every((c) => c != null && c >= 1 && c <= rows[row - 1].cells) &&
        cells.toSet().length == rows[row - 1].losing;
    if (ok) {
      values.add(AppleObservation(row, cells.cast<int>().toList()..sort()));
    } else {
      rejected.add(line);
    }
  }
  return ParsedRounds(values, rejected);
}

/// Données mathématiques du Casino dans Firestore :
/// - `casino_games/{clé}` : réglages du moteur (admin écrit, membres lisent) ;
/// - `casino_games/{clé}/rounds` : parties réellement observées (admin) ;
/// - `casino_analyses` : analyses lancées (le membre crée les siennes).
class CasinoDataRepository {
  final _db = FirebaseFirestore.instance;

  /// Nombre maximal de parties lues pour une analyse (les plus récentes).
  static const maxRounds = 5000;

  DocumentReference<Map<String, dynamic>> _game(String key) => _db.collection('casino_games').doc(key);
  CollectionReference<Map<String, dynamic>> _rounds(String key) => _game(key).collection('rounds');

  Stream<CasinoGameSettings> settings(String key, String gameName) =>
      _game(key).snapshots().map((s) => CasinoGameSettings.fromJson(s.data(), gameName));

  /// Enregistre les réglages et, s'ils changent, une entrée d'historique
  /// (`casino_games/{clé}/history`) : qui, quand, quelles valeurs avant / après.
  Future<void> saveSettings(String key, CasinoGameSettings s, {CasinoGameSettings? previous}) async {
    final changes = previous == null ? const <String, dynamic>{} : settingsDiff(previous, s);
    await _game(key).set(s.toJson(), SetOptions(merge: true));
    if (previous == null || changes.isNotEmpty) {
      // Écrit à part : si la règle Firestore de l'historique n'est pas encore
      // publiée, l'enregistrement des réglages réussit quand même.
      try {
        await _game(key).collection('history').add({
          'at': FieldValue.serverTimestamp(),
          'uid': FirebaseAuth.instance.currentUser?.uid,
          'changes': changes,
          'engineVersion': casinoEngineVersion,
        });
      } on FirebaseException catch (_) {}
    }
  }

  /// Historique des modifications des réglages, du plus récent au plus ancien.
  Stream<List<SettingsChange>> settingsHistory(String key, {int limit = 30}) => _game(key)
      .collection('history')
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots()
      .map((q) => q.docs.map((d) => SettingsChange.fromJson(d.data())).toList());

  /// Les parties, de la plus ancienne à la plus récente (ordre chronologique).
  Future<List<CasinoRound>> loadRounds(String key) async {
    final snap = await _rounds(key).orderBy('at', descending: true).limit(maxRounds).get();
    return snap.docs.map(CasinoRound.fromDoc).toList().reversed.toList();
  }

  Stream<List<CasinoRound>> latestRounds(String key, {int limit = 50}) =>
      _rounds(key)
          .orderBy('at', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs.map(CasinoRound.fromDoc).toList());

  /// Nombre de parties (agrégat côté serveur : ne lit pas les documents).
  Future<int> roundCount(String key) async => (await _rounds(key).count().get()).count ?? 0;

  /// Ajoute des parties dans l'ordre donné (la dernière = la plus récente).
  /// Chaque partie reçoit une heure distincte pour garder l'ordre exact.
  Future<void> addRounds(String key, List<Map<String, dynamic>> rounds, {DateTime? lastAt}) async {
    final end = lastAt ?? DateTime.now();
    for (var start = 0; start < rounds.length; start += 450) {
      final batch = _db.batch();
      final chunk = rounds.sublist(start, (start + 450).clamp(0, rounds.length));
      for (var i = 0; i < chunk.length; i++) {
        final index = start + i;
        final at = end.subtract(Duration(milliseconds: rounds.length - 1 - index));
        batch.set(_rounds(key).doc(), {
          ...chunk[i],
          'at': Timestamp.fromDate(at),
          'by': FirebaseAuth.instance.currentUser?.uid ?? '',
        });
      }
      await batch.commit();
    }
    await _game(key).set({'roundsUpdatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
  }

  /// Compteurs du laboratoire (admin) : nombre de lancements et de parties simulées.
  Future<void> recordLabRun(String key, int simulations, int elapsedMs) => _game(key).set({
        'labRuns': FieldValue.increment(1),
        'labSimulations': FieldValue.increment(simulations),
        'lastLabMs': elapsedMs,
        'lastLabAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Tous les réglages enregistrés (tableau de bord admin), par clé de jeu.
  Stream<Map<String, Map<String, dynamic>>> allSettings() => _db
      .collection('casino_games')
      .snapshots()
      .map((q) => {for (final d in q.docs) d.id: d.data()});

  Future<void> deleteRound(String key, String id) => _rounds(key).doc(id).delete();

  Future<void> clearRounds(String key) async {
    while (true) {
      final snap = await _rounds(key).limit(400).get();
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  Future<void> logAnalysis(Map<String, dynamic> data) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await _db.collection('casino_analyses').add({...data, 'uid': uid, 'createdAt': FieldValue.serverTimestamp()});
  }

  /// Les analyses du membre connecté pour un jeu, de la plus récente à la plus ancienne.
  Stream<List<CasinoAnalysisLog>> myAnalyses(String key) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _db.collection('casino_analyses').where('uid', isEqualTo: uid).snapshots().map((s) {
      final list = s.docs.map(CasinoAnalysisLog.fromDoc).where((a) => a.game == key).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list.take(10).toList();
    });
  }

  /// Admin : les dernières analyses de tous les membres.
  Stream<List<CasinoAnalysisLog>> allAnalyses({int limit = 200}) => _db
      .collection('casino_analyses')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(CasinoAnalysisLog.fromDoc).toList());
}

final casinoData = CasinoDataRepository();


/// Différences entre deux réglages : champ → {from, to} (horodatage exclu).
Map<String, dynamic> settingsDiff(CasinoGameSettings a, CasinoGameSettings b) {
  final x = a.toJson()..remove('updatedAt'), y = b.toJson()..remove('updatedAt');
  return {
    for (final k in {...x.keys, ...y.keys})
      if ('${x[k]}' != '${y[k]}') k: {'from': x[k], 'to': y[k]},
  };
}

class SettingsChange {
  final DateTime? at;
  final String? uid;
  final Map<String, dynamic> changes;

  const SettingsChange(this.at, this.uid, this.changes);

  factory SettingsChange.fromJson(Map<String, dynamic> j) => SettingsChange(
        (j['at'] as Timestamp?)?.toDate(),
        j['uid'] as String?,
        Map<String, dynamic>.from(j['changes'] as Map? ?? const {}),
      );
}
