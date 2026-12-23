import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'api_client.dart';

/// Portefeuille du parrain (document `affiliates/{uid}`, écrit par le serveur).
class AffiliateWallet {
  final String code;
  final int balance;
  final int held;
  final int totalEarned;
  final int totalWithdrawn;
  final int referredCount;
  final int paidReferrals;

  const AffiliateWallet({
    required this.code,
    required this.balance,
    required this.held,
    required this.totalEarned,
    required this.totalWithdrawn,
    required this.referredCount,
    required this.paidReferrals,
  });

  factory AffiliateWallet.fromMap(Map<String, dynamic> d) {
    int n(String k) => (d[k] as num?)?.toInt() ?? 0;
    return AffiliateWallet(
      code: (d['code'] as String?) ?? '',
      balance: n('balance'),
      held: n('held'),
      totalEarned: n('totalEarned'),
      totalWithdrawn: n('totalWithdrawn'),
      referredCount: n('referredCount'),
      paidReferrals: n('paidReferrals'),
    );
  }
}

/// Une ligne de l'historique : commission (+), retrait (-), remboursement (+).
class WalletEntry {
  final String type;
  final int amount;
  final String label;
  final String? fromName;
  final DateTime? createdAt;

  const WalletEntry(this.type, this.amount, this.label, this.fromName, this.createdAt);

  factory WalletEntry.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return WalletEntry(
      (d['type'] as String?) ?? '',
      (d['amount'] as num?)?.toInt() ?? 0,
      (d['label'] as String?) ?? '',
      d['fromName'] as String?,
      (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Une demande de retrait (`withdrawals/{id}`).
class Withdrawal {
  final String id;
  final String uid;
  final String email;
  final int amount;
  final String country;
  final String method;
  final String methodLabel;
  final String msisdn;
  final String fullName;
  final String status;
  final String? adminNote;
  final String? lastError;
  final bool paidManually;
  final DateTime? createdAt;

  const Withdrawal({
    required this.id,
    required this.uid,
    required this.email,
    required this.amount,
    required this.country,
    required this.method,
    required this.methodLabel,
    required this.msisdn,
    required this.fullName,
    required this.status,
    this.adminNote,
    this.lastError,
    this.paidManually = false,
    this.createdAt,
  });

  factory Withdrawal.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Withdrawal(
      id: doc.id,
      uid: (d['uid'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      amount: (d['amount'] as num?)?.toInt() ?? 0,
      country: (d['country'] as String?) ?? '',
      method: (d['method'] as String?) ?? '',
      methodLabel: (d['methodLabel'] as String?) ?? '',
      msisdn: (d['msisdn'] as String?) ?? '',
      fullName: (d['fullName'] as String?) ?? '',
      status: (d['status'] as String?) ?? 'pending',
      adminNote: d['adminNote'] as String?,
      lastError: d['lastError'] as String?,
      paidManually: d['paidManually'] == true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  String get statusLabel => switch (status) {
        'pending' => 'En attente de validation',
        'processing' => 'Envoi en cours',
        'paid' => 'Payé',
        'rejected' => 'Refusé',
        'failed' => 'Échoué (remboursé)',
        _ => status,
      };
}

/// Pays et réseaux acceptés pour les retraits (identiques à server/lib/rules.js).
class PayoutCountry {
  final String code;
  final String name;
  final String dial;
  final Map<String, String> methods;
  const PayoutCountry(this.code, this.name, this.dial, this.methods);
}

const List<PayoutCountry> kPayoutCountries = [
  PayoutCountry('BF', 'Burkina Faso', '226', {'orange_bf': 'Orange Money', 'moov_bf': 'Moov Money'}),
  PayoutCountry('CI', "Côte d'Ivoire", '225', {
    'orange_ci': 'Orange Money',
    'mtn_ci': 'MTN MoMo',
    'moov_ci': 'Moov Money',
    'wave_ci': 'Wave',
  }),
  PayoutCountry('SN', 'Sénégal', '221', {
    'orange_sn': 'Orange Money',
    'wave_sn': 'Wave',
    'freemoney_sn': 'Free Money',
    'wizall_sn': 'Wizall',
  }),
  PayoutCountry('ML', 'Mali', '223', {
    'orange_ml': 'Orange Money',
    'moov_ml': 'Moov Money',
    'mobi_cash_ml': 'Mobi Cash',
  }),
  PayoutCountry('TG', 'Togo', '228', {'moov_tg': 'Moov Money', 'togocel': 'Togocel Money'}),
  PayoutCountry('BJ', 'Bénin', '229', {
    'mtn_bj': 'MTN MoMo',
    'moov_bj': 'Moov Money',
    'celtiis_bj': 'Celtiis Cash',
  }),
];

/// "12500" -> "12 500 FCFA".
String formatFcfa(int amount) {
  final digits = amount.abs().toString();
  final out = StringBuffer(amount < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(' ');
    out.write(digits[i]);
  }
  return '$out FCFA';
}

class AffiliateService {
  final _db = FirebaseFirestore.instance;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Crée le code de parrainage s'il n'existe pas encore (serveur).
  Future<String> ensureCode() async {
    final data = await callServer('/api/affiliate/me');
    return (data['code'] as String?) ?? '';
  }

  Stream<AffiliateWallet?> wallet() {
    final uid = _uid;
    if (uid == null) return Stream.value(null);
    return _db.collection('affiliates').doc(uid).snapshots().map(
          (s) => s.exists ? AffiliateWallet.fromMap(s.data()!) : null,
        );
  }

  /// Code du parrain déjà saisi (null si aucun), et si le compte a déjà payé.
  Stream<({String? referredByCode, bool hasPaid})> sponsorship() {
    final uid = _uid;
    if (uid == null) return Stream.value((referredByCode: null, hasPaid: false));
    return _db.collection('users').doc(uid).snapshots().map((s) {
      final d = s.data() ?? const {};
      return (referredByCode: d['referredByCode'] as String?, hasPaid: d['hasPaid'] == true);
    });
  }

  Stream<List<WalletEntry>> history() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db
        .collection('wallet_transactions')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((q) {
      final list = q.docs.map(WalletEntry.fromDoc).toList();
      list.sort((a, b) => (b.createdAt ?? DateTime(2100)).compareTo(a.createdAt ?? DateTime(2100)));
      return list;
    });
  }

  Stream<List<Withdrawal>> myWithdrawals() {
    final uid = _uid;
    if (uid == null) return Stream.value(const []);
    return _db.collection('withdrawals').where('uid', isEqualTo: uid).snapshots().map((q) {
      final list = q.docs.map(Withdrawal.fromDoc).toList();
      list.sort((a, b) => (b.createdAt ?? DateTime(2100)).compareTo(a.createdAt ?? DateTime(2100)));
      return list;
    });
  }

  Future<void> applyCode(String code) => callServer('/api/affiliate/apply', {'code': code});

  Future<void> requestWithdrawal({
    required int amount,
    required String country,
    required String method,
    required String msisdn,
    required String fullName,
  }) =>
      callServer('/api/affiliate/withdraw', {
        'amount': amount,
        'country': country,
        'method': method,
        'msisdn': msisdn,
        'fullName': fullName,
      });

  // ------------------------------------------------------------ admin

  Stream<List<Withdrawal>> allWithdrawals() {
    return _db
        .collection('withdrawals')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((q) => q.docs.map(Withdrawal.fromDoc).toList());
  }

  Future<String> adminAction(String id, String action, [String note = '']) async {
    final data = await callServer('/api/admin/withdrawal', {'id': id, 'action': action, 'note': note});
    return (data['status'] as String?) ?? '';
  }
}

final affiliateService = AffiliateService();
