import 'package:flutter/material.dart';

/// One reply left under an [Announcement].
class AnnouncementReply {
  final String id;
  final String authorName;
  final Color authorColor;
  final String message;
  final DateTime createdAt;
  int likeCount;
  bool likedByMe;

  /// True for an official reply from the app's team (shown with a badge).
  final bool isTeam;

  AnnouncementReply({
    required this.id,
    required this.authorName,
    required this.authorColor,
    required this.message,
    required this.createdAt,
    this.likeCount = 0,
    this.likedByMe = false,
    this.isTeam = false,
  });
}

/// A post published in the "ANNONCES" feed, with its replies and reactions.
class Announcement {
  final String id;
  final String authorName;
  final Color authorColor;
  final String message;
  final DateTime createdAt;
  final bool verified;
  int likeCount;
  bool likedByMe;
  final List<AnnouncementReply> replies;

  Announcement({
    required this.id,
    required this.authorName,
    required this.authorColor,
    required this.message,
    required this.createdAt,
    this.verified = false,
    this.likeCount = 0,
    this.likedByMe = false,
    List<AnnouncementReply>? replies,
  }) : replies = replies ?? [];
}
