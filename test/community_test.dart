import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/services/community_repository.dart';

void main() {
  test('Idée : nom et texte obligatoires, longueurs bornées', () {
    expect(checkIdea('', 'Une bonne idée'), isNotNull);
    expect(checkIdea('Awa', 'abc'), isNotNull);
    expect(checkIdea('Awa', 'x' * (ideaMaxLength + 1)), isNotNull);
    expect(checkIdea('A' * (nameMaxLength + 1), 'Une bonne idée'), isNotNull);
    expect(checkIdea('Awa', 'Ajouter le basket'), isNull);
  });

  test('Preuve code N23 : nom, bookmaker et ID obligatoires', () {
    expect(checkProof('', '1xBet', '123456'), isNotNull);
    expect(checkProof('Awa', '', '123456'), isNotNull);
    expect(checkProof('Awa', '1xBet', '  '), isNotNull);
    expect(
      checkProof('Awa', '1xBet', '9' * (accountIdMaxLength + 1)),
      isNotNull,
    );
    expect(checkProof('Awa', '1xBet', '123456789'), isNull);
  });

  test('Statuts de preuve', () {
    expect(ProofStatus.pending.label, 'En cours de vérification');
    expect(ProofStatus.values.asNameMap()['approved'], ProofStatus.approved);
  });

  test('Parrainage : 10 filleuls validés = 1 mois VIP, chaque personne compte une fois', () {
    PromoProof p(String uid, ProofStatus s) => PromoProof(
      id: uid + s.name,
      uid: uid,
      name: uid,
      bookmaker: '1xBet',
      accountId: '1',
      status: s,
    );
    final nine = [for (var i = 0; i < 9; i++) p('u$i', ProofStatus.approved)];
    expect(validatedReferrals(nine), 9);
    expect(rewardsEarned(validatedReferrals(nine)), 0);
    final withDuplicateAndPending = [
      ...nine,
      p('u0', ProofStatus.approved), // même personne : ne compte pas deux fois
      p('u9', ProofStatus.pending), // pas encore validé
      p('u10', ProofStatus.rejected),
    ];
    expect(validatedReferrals(withDuplicateAndPending), 9);
    final ten = [...nine, p('u9', ProofStatus.approved)];
    expect(rewardsEarned(validatedReferrals(ten)), 1);
    expect(rewardsEarned(25), 2);
    expect(rewardDays, 30);
    expect(const ReferralProgress(validated: 13, rewards: 1).towardNext, 3);
  });

  test('Deux compteurs séparés : bookmaker et VIP payants', () {
    expect(RewardTrack.values.asNameMap()['paid'], RewardTrack.paid);
    expect(RewardTrack.paid.label, 'filleuls VIP payants');
    // 12 filleuls payants et 7 filleuls bookmaker : 1 mois (payants), 0 (bookmaker).
    expect(rewardsEarned(12), 1);
    expect(rewardsEarned(7), 0);
  });
}
