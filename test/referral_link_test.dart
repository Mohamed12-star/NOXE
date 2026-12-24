import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/services/api_client.dart';
import 'package:noxe/services/referral_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Lien de parrainage', () {
    expect(referralLinkFor('ABC234'), 'https://n23-pronos.vercel.app/?ref=ABC234');
  });

  test('Code nettoyé comme sur le serveur', () {
    expect(normalizeReferral(' abc-234 '), 'ABC234');
    expect(normalizeReferral('ABC23'), isNull);
    expect(normalizeReferral(null), isNull);
    expect(normalizeReferral('<b>'), isNull);
  });

  test('Le code du lien est gardé puis appliqué une fois', () async {
    await ReferralLink.captureFromUrl(Uri.parse('https://n23-pronos.vercel.app/?ref=abc234'));
    expect(await ReferralLink.pending(), 'ABC234');
    final sent = <String>[];
    final outcome = await ReferralLink.applyPending(apply: (c) async => sent.add(c));
    expect(outcome?.applied, isTrue);
    expect(sent, ['ABC234']);
    expect(await ReferralLink.pending(), isNull);
    expect(await ReferralLink.applyPending(apply: (c) async => sent.add(c)), isNull);
    expect(sent.length, 1);
  });

  test('Adresse sans code : rien n\'est gardé', () async {
    await ReferralLink.captureFromUrl(Uri.parse('https://n23-pronos.vercel.app/'));
    expect(await ReferralLink.pending(), isNull);
  });

  test('Refus du serveur : code oublié, message affiché', () async {
    await ReferralLink.captureFromUrl(Uri.parse('https://x/?ref=ABC234'));
    final outcome = await ReferralLink.applyPending(
      apply: (_) async => throw const ApiException('Vous ne pouvez pas utiliser votre propre code.', 400),
    );
    expect(outcome?.applied, isFalse);
    expect(outcome?.message, contains('propre code'));
    expect(await ReferralLink.pending(), isNull);
  });

  test('Déjà parrainé : code oublié sans message', () async {
    await ReferralLink.captureFromUrl(Uri.parse('https://x/?ref=ABC234'));
    final outcome = await ReferralLink.applyPending(
      apply: (_) async => throw const ApiException('Vous avez déjà un parrain.', 409),
    );
    expect(outcome, isNull);
    expect(await ReferralLink.pending(), isNull);
  });

  test('Pas de réseau : code gardé pour la prochaine fois', () async {
    await ReferralLink.captureFromUrl(Uri.parse('https://x/?ref=ABC234'));
    final outcome = await ReferralLink.applyPending(
      apply: (_) async => throw const ApiException('Pas de connexion internet. Réessayez.'),
    );
    expect(outcome, isNull);
    expect(await ReferralLink.pending(), 'ABC234');
  });
}
