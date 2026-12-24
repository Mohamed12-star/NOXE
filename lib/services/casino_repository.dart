import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Un jeu de casino chez un bookmaker (Aviator, Lucky Jet, Mines…).
class CasinoGame {
  String name;
  String image;
  String link;

  /// Prédiction / contenu publié par l'admin pour ce jeu (ses algorithmes).
  String prediction;
  DateTime? updatedAt;

  CasinoGame({required this.name, this.image = '', this.link = '', this.prediction = '', this.updatedAt});

  factory CasinoGame.fromJson(Map<String, dynamic> j) => CasinoGame(
    name: (j['name'] as String?) ?? '',
    image: (j['image'] as String?) ?? '',
    link: (j['link'] as String?) ?? '',
    prediction: (j['prediction'] as String?) ?? '',
    updatedAt: (j['updatedAt'] is Timestamp) ? (j['updatedAt'] as Timestamp).toDate() : null,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'image': image,
    'link': link,
    'prediction': prediction,
    if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
  };
}

/// Un bookmaker (1win, 1xBet, Melbet…) et ses jeux.
class CasinoBookmaker {
  String name;
  String logo;

  /// Couleur de fond de sa tuile, ex. "#1E2A4A".
  String color;
  String link;
  String promoCode;
  List<CasinoGame> games;

  CasinoBookmaker({
    required this.name,
    this.logo = '',
    this.color = '#1A1A2E',
    this.link = '',
    this.promoCode = '',
    List<CasinoGame>? games,
  }) : games = games ?? [];

  Color get background {
    final hex = color.replaceAll('#', '').trim();
    final v = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
    return v == null ? const Color(0xFF1A1A2E) : Color(v);
  }

  factory CasinoBookmaker.fromJson(Map<String, dynamic> j) => CasinoBookmaker(
    name: (j['name'] as String?) ?? '',
    logo: (j['logo'] as String?) ?? '',
    color: (j['color'] as String?) ?? '#1A1A2E',
    link: (j['link'] as String?) ?? '',
    promoCode: (j['promoCode'] as String?) ?? '',
    games: (j['games'] as List? ?? const [])
        .whereType<Map>()
        .map((g) => CasinoGame.fromJson(Map<String, dynamic>.from(g)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'logo': logo,
    'color': color,
    'link': link,
    'promoCode': promoCode,
    'games': games.map((g) => g.toJson()).toList(),
  };
}

/// Section Casino (VIP), stockée dans Firestore `config/casino` : tout le
/// monde lit, seul l'admin écrit (règles déjà en place pour `config`).
class CasinoRepository {
  final _doc = FirebaseFirestore.instance.collection('config').doc('casino');

  Stream<List<CasinoBookmaker>> bookmakers() => _doc.snapshots().map((snap) {
    final list = snap.data()?['bookmakers'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((b) => CasinoBookmaker.fromJson(Map<String, dynamic>.from(b)))
        .where((b) => b.name.isNotEmpty)
        .toList();
  });

  Future<void> save(List<CasinoBookmaker> list) =>
      _doc.set({'bookmakers': list.map((b) => b.toJson()).toList(), 'updatedAt': FieldValue.serverTimestamp()});
}

final casinoRepository = CasinoRepository();
