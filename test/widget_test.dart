import 'package:noxe/services/wikipedia_logos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/models/match_model.dart';
import 'package:noxe/services/update_checker.dart';
import 'package:noxe/data/vip_plans.dart';
import 'package:noxe/services/keys_export.dart';
import 'package:noxe/services/affiliate_service.dart';

void main() {
  _scoreTests();
  _versionTests();
  test('Formules VIP : prix et commissions de parrainage', () {
    expect(kWeeklyPlan.priceLabel, '1 500 FCFA');
    expect(kWeeklyPlan.commission, 500);
    expect(kMonthlyPlan.priceLabel, '5 000 FCFA');
    expect(kMonthlyPlan.commission, 1000);
    expect(kMinWithdrawal, 2000);
  });
  test('Montants FCFA lisibles', () {
    expect(formatFcfa(500), '500 FCFA');
    expect(formatFcfa(12500), '12 500 FCFA');
    expect(formatFcfa(1000000), '1 000 000 FCFA');
    expect(formatFcfa(-2000), '-2 000 FCFA');
  });

  test('Export des clés : une clé par ligne (.txt) et en-tête + lignes (.csv)', () {
    final rows = <Map<String, Object?>>[
      {'key': 'ABCDEFGH2345', 'plan': 'month', 'days': 30, 'status': 'non_activee'},
      {'key': 'JKLMNPQR6789', 'plan': 'week', 'days': 7, 'status': 'non_activee'},
    ];
    final txt = KeysExport.toTxt(rows).split('\n');
    expect(txt, ['N23-ABCD-EFGH-2345', 'N23-JKLM-NPQR-6789']);

    final csv = KeysExport.toCsv(rows).split('\n');
    expect(csv.first, 'cle,formule,jours,statut,active_le,fin_le,compte');
    expect(csv.length, 3);
    expect(csv[1].startsWith('N23-ABCD-EFGH-2345,month,30,non_activee'), isTrue);
  });
}

// Le résultat "2-0" s'affiche comme un score de chaque côté ; un texte reste un texte.
void _scoreTests() {
  MatchModel match(String result) => MatchModel(
    id: 'x',
    leagueName: 'L',
    flagEmoji: '',
    time: '',
    status: MatchResultStatus.win,
    homeTeam: const TeamModel(name: 'A', initials: 'A', logoColor: Colors.blue),
    awayTeam: const TeamModel(name: 'B', initials: 'B', logoColor: Colors.red),
    prediction: const PredictionModel(labelKey: 'p', odds: 1.5),
    resultText: result,
  );
  test('Lecture du résultat saisi', () {
    expect(match('2-0').parsedScore, (2, 0));
    expect(match(' 3 : 1 ').parsedScore, (3, 1));
    expect(match('Victoire de PSG').parsedScore, isNull);
    expect(match('').parsedScore, isNull);
  });
}

// Comparaison des versions pour la mise à jour obligatoire.
void _versionTests() {
  test('Comparaison des versions', () {
    expect(isOlderVersion('1.0.0', '1.0.2'), isTrue);
    expect(isOlderVersion('1.0.2', '1.0.2'), isFalse);
    expect(isOlderVersion('1.0.9', '1.1.0'), isTrue);
    expect(isOlderVersion('1.1.0', '1.0.9'), isFalse);
    expect(isOlderVersion('1.0.2+3', '1.0.2'), isFalse);
    expect(isOlderVersion('0.9.0', '1.0.0'), isTrue);
  });

  test('Wikipédia : seuls les vrais logos sont gardés', () {
    expect(WikipediaLogos.looksLikeLogo('Arsenal', 'Arsenal F.C.', 'https://x/250px-Arsenal_FC.svg.png'), isTrue);
    expect(WikipediaLogos.looksLikeLogo('ASEC Mimosas', 'ASEC Mimosas', 'https://x/250px-ASEC_Mimosas.png'), isTrue);
    expect(
      WikipediaLogos.looksLikeLogo('Africa Sports', 'Africa Sports National', 'https://x/250px-Clube.JPG'),
      isFalse,
    );
    expect(WikipediaLogos.looksLikeLogo("Ligue 1 Côte d'Ivoire", 'Ligue 1', 'https://x/Logo_Ligue_1.svg.png'), isFalse);
  });
}
