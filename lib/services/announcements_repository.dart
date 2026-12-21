import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../auth/user_role.dart';
import '../models/announcement_model.dart';

/// Read/write access to the "ANNONCES" feed.
abstract class AnnouncementsRepository extends ChangeNotifier {
  List<Announcement> get announcements;

  void publish({required String authorName, required String message});

  /// A reply from a regular user: stays on that user's phone only.
  void reply({
    required String announcementId,
    required String authorName,
    required String message,
  });

  /// An official reply from the team (admin only), visible to everyone.
  void teamReply({
    required String announcementId,
    required String profileName,
    required String message,
  });

  void toggleLike(String announcementId);

  void toggleReplyLike(String announcementId, String replyId);
}

/// Announcements live in the Firestore `announcements` collection, and team
/// replies in `announcements/{id}/replies`:
/// - everyone can read them (so every user sees what the admin publishes);
/// - only the admin can write them (enforced by firestore.rules, not just
///   by the UI).
///
/// A regular user's own replies and likes are deliberately local to their
/// device: kept in memory on their own phone and not sent anywhere.
class FirestoreAnnouncementsRepository extends AnnouncementsRepository {
  static const _teamColor = Color(0xFFFFC72C);

  final _collection = FirebaseFirestore.instance.collection('announcements');
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _replySubscriptions = {};

  List<Announcement> _announcements = [];

  // Team replies coming from Firestore, keyed by announcement id.
  final Map<String, List<AnnouncementReply>> _teamReplies = {};

  // Local-only state, kept across snapshot refreshes, keyed by announcement id.
  final Set<String> _likedAnnouncements = {};
  final Map<String, List<AnnouncementReply>> _localReplies = {};
  int _nextReplyId = 1;

  FirestoreAnnouncementsRepository() {
    _subscription = _collection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(_onSnapshot, onError: (_) {
      // Offline / permission problem: keep showing what we have.
    });
  }

  @override
  List<Announcement> get announcements => List.unmodifiable(_announcements);

  void _onSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final ids = snapshot.docs.map((d) => d.id).toSet();

    // Stop listening to replies of announcements that no longer exist.
    for (final id in _replySubscriptions.keys.toList()) {
      if (!ids.contains(id)) {
        _replySubscriptions.remove(id)?.cancel();
        _teamReplies.remove(id);
      }
    }
    // Start listening to replies of new announcements.
    for (final id in ids) {
      _replySubscriptions.putIfAbsent(id, () => _listenToReplies(id));
    }

    _announcements = snapshot.docs.map(_fromDoc).toList();
    notifyListeners();
  }

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>> _listenToReplies(String id) {
    return _collection
        .doc(id)
        .collection('replies')
        .orderBy('createdAt')
        .snapshots()
        .listen((snapshot) {
      _teamReplies[id] = snapshot.docs.map((d) {
        final data = d.data();
        final timestamp = data['createdAt'];
        return AnnouncementReply(
          id: d.id,
          authorName: (data['authorName'] as String?) ?? 'N23',
          authorColor: _teamColor,
          message: (data['message'] as String?) ?? '',
          createdAt: timestamp is Timestamp ? timestamp.toDate() : DateTime.now(),
          isTeam: true,
        );
      }).toList();
      _rebuildFromCache();
    }, onError: (_) {});
  }

  List<AnnouncementReply> _mergedReplies(String id) => [
        ...(_teamReplies[id] ?? const <AnnouncementReply>[]),
        ...(_localReplies[id] ?? const <AnnouncementReply>[]),
      ];

  Announcement _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final timestamp = data['createdAt'];
    final liked = _likedAnnouncements.contains(doc.id);
    return Announcement(
      id: doc.id,
      authorName: (data['authorName'] as String?) ?? 'N23',
      authorColor: _teamColor,
      message: (data['message'] as String?) ?? '',
      createdAt: timestamp is Timestamp ? timestamp.toDate() : DateTime.now(),
      verified: true,
      likeCount: liked ? 1 : 0,
      likedByMe: liked,
      replies: _mergedReplies(doc.id),
    );
  }

  @override
  void publish({required String authorName, required String message}) {
    if (authController.role != UserRole.admin) return;
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    _collection.add({
      'authorName': authorName,
      'message': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
    // The snapshot listener adds it to the feed (also instantly, offline).
  }

  @override
  void teamReply({
    required String announcementId,
    required String profileName,
    required String message,
  }) {
    if (authController.role != UserRole.admin) return;
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    _collection.doc(announcementId).collection('replies').add({
      'authorName': profileName,
      'message': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  void reply({
    required String announcementId,
    required String authorName,
    required String message,
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    final replies = _localReplies.putIfAbsent(announcementId, () => []);
    replies.add(
      AnnouncementReply(
        id: 'r${_nextReplyId++}',
        authorName: authorName,
        authorColor: _colorFor(authorName),
        message: trimmed,
        createdAt: DateTime.now(),
      ),
    );
    _rebuildFromCache();
  }

  @override
  void toggleLike(String announcementId) {
    if (!_likedAnnouncements.add(announcementId)) {
      _likedAnnouncements.remove(announcementId);
    }
    _rebuildFromCache();
  }

  @override
  void toggleReplyLike(String announcementId, String replyId) {
    final replies = _localReplies[announcementId];
    if (replies == null) return;
    for (final reply in replies) {
      if (reply.id == replyId) {
        reply.likedByMe = !reply.likedByMe;
        reply.likeCount += reply.likedByMe ? 1 : -1;
        notifyListeners();
        return;
      }
    }
  }

  /// Re-derives the visible list after a purely local change.
  void _rebuildFromCache() {
    _announcements = _announcements.map((a) {
      final liked = _likedAnnouncements.contains(a.id);
      return Announcement(
        id: a.id,
        authorName: a.authorName,
        authorColor: a.authorColor,
        message: a.message,
        createdAt: a.createdAt,
        verified: a.verified,
        likeCount: liked ? 1 : 0,
        likedByMe: liked,
        replies: _mergedReplies(a.id),
      );
    }).toList();
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    for (final sub in _replySubscriptions.values) {
      sub.cancel();
    }
    super.dispose();
  }

  static const List<Color> _palette = [
    Color(0xFF2ECE89),
    Color(0xFFFFA726),
    Color(0xFF8E24AA),
    Color(0xFF42A5F5),
    Color(0xFFEF5350),
  ];

  Color _colorFor(String name) => _palette[name.hashCode.abs() % _palette.length];
}
