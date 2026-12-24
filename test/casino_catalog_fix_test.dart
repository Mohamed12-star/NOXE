import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/casino_math/odds_engine.dart';
import 'package:noxe/casino_math/value_status.dart';
import 'package:noxe/services/casino_data_repository.dart';
import 'package:noxe/widgets/casino_analysis_view.dart';

void main() {
  test('Penalty (1win Games) : échelle ×1,92 → ×30,72, 1 chance sur 2 par tir', () {
    final s = CasinoGameSettings.defaults('Penalty');
    expect(s.rulesStatus, ValueStatus.estimated);
    expect(s.rtp, 0.96);
    final bets = oddsBets(s.oddsConfig);
    expect(bets.map((b) => b.multiplier), [1.92, 3.84, 7.68, 15.36, 30.72]);
    for (final b in bets) {
      expect(b.probability * b.multiplier, closeTo(0.96, 1e-9));
    }
  });

  test('Punch It : 9 étapes, ×388 au bout, RTP 96 % à chaque étape', () {
    final s = CasinoGameSettings.defaults('Punch It');
    final bets = oddsBets(s.oddsConfig);
    expect(bets.length, 9);
    expect(bets.first.label, '1 coup réussi');
    expect(bets.last.multiplier, closeTo(388, 0.01));
    for (final b in bets) {
      expect(b.probability * b.multiplier, closeTo(0.96, 0.005));
    }
  });

  test('King Thimbles : RTP 95 %, gain ×2,85', () {
    final s = CasinoGameSettings.defaults('King Thimbles');
    expect(s.rtp, 0.95);
    expect(mult(oddsCoteBet(oddsBets(s.oddsConfig))!.multiplier), '×2,85');
  });
}
