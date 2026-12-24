import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Idée envoyée par un abonné (collection `ideas`).
class Idea {
  final String id, uid, name, text;
  final DateTime? createdAt;
  final bool read;

  const Idea({
    required this.id,
    required this.uid,
    required this.name,
    required this.text,
    this.createdAt,
    this.read = false,
  });

  factory Idea.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return Idea(
      id: d.id,
      uid: j['uid'] as String? ?? '',
      name: j['name'] as String? ?? '',
      text: j['text'] as String? ?? '',
      createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
      read: j['read'] as bool? ?? false,
    );
  }
}

enum ProofStatus { pending, approved, rejected }

extension ProofStatusLabel on ProofStatus {
  String get label => switch (this) {
    ProofStatus.pending => 'En cours de vérification',
    ProofStatus.approved => 'Validée',
    ProofStatus.rejected => 'Refusée',
  };
}

/// Preuve d'inscription avec le code promo N23 (collection `promo_proofs`).
/// L'abonné donne l'identifiant de son compte chez le bookmaker ; l'admin le
/// retrouve dans son espace affilié du bookmaker avant de valider.
class PromoProof {
  final String id, uid, name, bookmaker, accountId, contact, note, adminNote;

  /// Code de parrainage du parrain de l'abonné (vide s'il n'en a pas).
  final String referredByCode;
  final ProofStatus status;
  final DateTime? createdAt;

  const PromoProof({
    required this.id,
    required this.uid,
    required this.name,
    required this.bookmaker,
    required this.accountId,
    this.contact = '',
    this.note = '',
    this.adminNote = '',
    this.referredByCode = '',
    this.status = ProofStatus.pending,
    this.createdAt,
  });

  factory PromoProof.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return PromoProof(
      id: d.id,
      uid: j['uid'] as String? ?? '',
      name: j['name'] as String? ?? '',
      bookmaker: j['bookmaker'] as String? ?? '',
      accountId: j['accountId'] as String? ?? '',
      contact: j['contact'] as String? ?? '',
      note: j['note'] as String? ?? '',
      adminNote: j['adminNote'] as String? ?? '',
      referredByCode: j['referredByCode'] as String? ?? '',
      status:
          ProofStatus.values.asNameMap()[j['status']] ?? ProofStatus.pending,
      createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Récompense de parrainage : tous les [rewardEvery] filleuls validés (compte
/// bookmaker créé avec le code N23 et preuve validée par l'admin), le parrain
/// reçoit [rewardDays] jours de VIP, quelle que soit sa formule.
const rewardEvery = 10;
const rewardDays = 30;

/// Nombre de filleuls validés : une personne compte une seule fois, même si
/// elle a envoyé plusieurs preuves.
int validatedReferrals(Iterable<PromoProof> proofs) => proofs
    .where((p) => p.status == ProofStatus.approved)
    .map((p) => p.uid)
    .toSet()
    .length;

/// Nombre de récompenses dues pour [validated] filleuls validés.
int rewardsEarned(int validated) => validated ~/ rewardEvery;

/// Progression du parrain (document `referral_progress/{uid}`, écrit par l'admin).
class ReferralProgress {
  final int validated;
  final int rewards;

  const ReferralProgress({this.validated = 0, this.rewards = 0});

  int get towardNext => validated % rewardEvery;
}

/// Les deux façons pour un filleul de compter, chacune avec son propre compteur :
/// - [bookmaker] : compte bookmaker créé avec le code N23, preuve validée ;
/// - [paid] : abonnement VIP payé dans l'application.
enum RewardTrack { bookmaker, paid }

extension RewardTrackLabel on RewardTrack {
  String get label => switch (this) {
    RewardTrack.bookmaker => 'filleuls bookmaker N23 validés',
    RewardTrack.paid => 'filleuls VIP payants',
  };
}

/// Récompense VIP offerte (collection `rewards`) : une clé d'activation liée.
class Reward {
  final String id, uid, keyId;
  final int days, milestone;
  final RewardTrack track;
  final bool claimed;
  final DateTime? createdAt;

  const Reward({
    required this.id,
    required this.uid,
    required this.keyId,
    required this.days,
    required this.milestone,
    this.track = RewardTrack.bookmaker,
    this.claimed = false,
    this.createdAt,
  });

  factory Reward.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return Reward(
      id: d.id,
      uid: j['uid'] as String? ?? '',
      keyId: j['keyId'] as String? ?? '',
      days: (j['days'] as num?)?.toInt() ?? rewardDays,
      milestone: (j['milestone'] as num?)?.toInt() ?? rewardEvery,
      track:
          RewardTrack.values.asNameMap()[j['track']] ?? RewardTrack.bookmaker,
      claimed: j['claimed'] as bool? ?? false,
      createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Limites de saisie (mêmes valeurs dans firestore.rules).
const ideaMaxLength = 2000;
const nameMaxLength = 80;
const accountIdMaxLength = 40;

/// Vérifie une saisie ; renvoie un message d'erreur ou null.
String? checkIdea(String name, String text) {
  if (name.trim().isEmpty) return 'Indiquez votre nom.';
  if (name.trim().length > nameMaxLength) return 'Nom trop long.';
  if (text.trim().length < 5) {
    return 'Écrivez votre idée (5 caractères au moins).';
  }
  if (text.trim().length > ideaMaxLength) {
    return 'Idée trop longue ($ideaMaxLength caractères au plus).';
  }
  return null;
}

String? checkProof(String name, String bookmaker, String accountId) {
  if (name.trim().isEmpty) return 'Indiquez votre nom.';
  if (name.trim().length > nameMaxLength) return 'Nom trop long.';
  if (bookmaker.trim().isEmpty) return 'Choisissez le bookmaker.';
  final id = accountId.trim();
  if (id.isEmpty) return 'Indiquez l\'identifiant de votre compte (ID joueur).';
  if (id.length > accountIdMaxLength) return 'Identifiant trop long.';
  return null;
}

class CommunityRepository {
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _ideas =>
      _db.collection('ideas');
  CollectionReference<Map<String, dynamic>> get _proofs =>
      _db.collection('promo_proofs');

  String get _uid {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) throw StateError('Connectez-vous pour envoyer.');
    return u.uid;
  }

  Future<void> submitIdea({required String name, required String text}) =>
      _ideas.add({
        'uid': _uid,
        'name': name.trim(),
        'text': text.trim(),
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> submitProof({
    required String name,
    required String bookmaker,
    required String accountId,
    String contact = '',
    String note = '',
  }) async {
    final uid = _uid;
    final user = await _db.collection('users').doc(uid).get();
    final code = user.data()?['referredByCode'] as String? ?? '';
    await _proofs.add({
      'uid': uid,
      'referredByCode': code,
      'name': name.trim(),
      'bookmaker': bookmaker.trim(),
      'accountId': accountId.trim(),
      'contact': contact.trim(),
      'note': note.trim(),
      'status': ProofStatus.pending.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Progression du parrain connecté.
  Stream<ReferralProgress> myProgress() =>
      _db.collection('referral_progress').doc(_uid).snapshots().map((s) {
        final j = s.data() ?? const {};
        return ReferralProgress(
          validated: (j['validated'] as num?)?.toInt() ?? 0,
          rewards: (j['rewards'] as num?)?.toInt() ?? 0,
        );
      });

  Stream<List<Reward>> myRewards() => _db
      .collection('rewards')
      .where('uid', isEqualTo: _uid)
      .snapshots()
      .map(
        (s) => _sorted(s.docs.map(Reward.fromDoc).toList(), (r) => r.createdAt),
      );

  Future<void> markRewardClaimed(String id) =>
      _db.collection('rewards').doc(id).update({'claimed': true});

  Stream<List<PromoProof>> myProofs() => _proofs
      .where('uid', isEqualTo: _uid)
      .snapshots()
      .map(
        (s) => _sorted(
          s.docs.map(PromoProof.fromDoc).toList(),
          (p) => p.createdAt,
        ),
      );

  Stream<List<Idea>> myIdeas() => _ideas
      .where('uid', isEqualTo: _uid)
      .snapshots()
      .map(
        (s) => _sorted(s.docs.map(Idea.fromDoc).toList(), (i) => i.createdAt),
      );

  // ----- admin

  Stream<List<Idea>> allIdeas() => _ideas
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Idea.fromDoc).toList());

  Stream<List<PromoProof>> allProofs() => _proofs
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(PromoProof.fromDoc).toList());

  Future<void> markIdeaRead(String id, bool read) =>
      _ideas.doc(id).update({'read': read});

  Future<void> setProofStatus(
    String id,
    ProofStatus status, {
    String adminNote = '',
  }) => _proofs.doc(id).update({
    'status': status.name,
    'adminNote': adminNote.trim(),
    'reviewedAt': FieldValue.serverTimestamp(),
  });

  /// Après une validation : recompte les filleuls validés du parrain [code],
  /// met à jour sa progression et crée les récompenses dues (une clé VIP de
  /// [rewardDays] jours par tranche de [rewardEvery]). Renvoie le nombre de
  /// nouvelles récompenses.
  Future<int> updateReferralRewards(String code) async {
    if (code.isEmpty) return 0;
    final affiliates = await _db
        .collection('affiliates')
        .where('code', isEqualTo: code)
        .limit(1)
        .get();
    if (affiliates.docs.isEmpty) return 0;
    final sponsorUid = affiliates.docs.first.id;
    final proofs = await _proofs.where('referredByCode', isEqualTo: code).get();
    final validated = validatedReferrals(proofs.docs.map(PromoProof.fromDoc));
    final batch = _db.batch();
    final given = await _grant(
      batch,
      sponsorUid,
      RewardTrack.bookmaker,
      rewardsEarned(validated),
    );
    batch.set(_db.collection('referral_progress').doc(sponsorUid), {
      'validated': validated,
      'rewards': given.total,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return given.created;
  }

  /// Filleuls VIP payants (compteur `paidReferrals` tenu par le serveur à
  /// chaque premier abonnement payé d'un filleul) : crée les mois VIP dus à
  /// chaque parrain. Sans effet si tout est à jour. Renvoie le nombre créé.
  Future<int> updatePaidRewards() async {
    final sponsors = await _db
        .collection('affiliates')
        .where('paidReferrals', isGreaterThanOrEqualTo: rewardEvery)
        .get();
    var created = 0;
    for (final s in sponsors.docs) {
      final paid = (s.data()['paidReferrals'] as num?)?.toInt() ?? 0;
      final batch = _db.batch();
      final given = await _grant(
        batch,
        s.id,
        RewardTrack.paid,
        rewardsEarned(paid),
      );
      if (given.created > 0) {
        await batch.commit();
        created += given.created;
      }
    }
    return created;
  }

  /// Ajoute à [batch] les récompenses manquantes de [sponsorUid] sur [track]
  /// pour en avoir [due] au total.
  Future<({int created, int total})> _grant(
    WriteBatch batch,
    String sponsorUid,
    RewardTrack track,
    int due,
  ) async {
    final existing = await _db
        .collection('rewards')
        .where('uid', isEqualTo: sponsorUid)
        .get();
    final already = existing.docs
        .map(Reward.fromDoc)
        .where((r) => r.track == track)
        .length;
    final random = math.Random.secure();
    var created = 0;
    for (var r = already; r < due; r++) {
      final key = List.generate(
        12,
        (_) => _keyAlphabet[random.nextInt(_keyAlphabet.length)],
      ).join();
      batch.set(_db.collection('activation_keys').doc(key), {
        'plan': 'referral_reward_${track.name}',
        'days': rewardDays,
        'used': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('rewards').doc(), {
        'uid': sponsorUid,
        'keyId': key,
        'track': track.name,
        'days': rewardDays,
        'milestone': (r + 1) * rewardEvery,
        'claimed': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      created++;
    }
    return (created: created, total: math.max(due, already));
  }

  static const _keyAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static List<T> _sorted<T>(List<T> list, DateTime? Function(T) at) => list
    ..sort(
      (a, b) => (at(b) ?? DateTime(2100)).compareTo(at(a) ?? DateTime(2100)),
    );
}

final communityRepository = CommunityRepository();
