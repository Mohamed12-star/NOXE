import 'package:flutter/widgets.dart';

DateTime? _lastPush;

/// Ouvre un écran, sauf si un autre vient d'être ouvert à l'instant : un
/// double toucher (téléphone lent) n'ouvre plus deux fois le même écran.
Future<T?> pushOnce<T extends Object?>(BuildContext context, Route<T> route) {
  final now = DateTime.now();
  final last = _lastPush;
  if (last != null && now.difference(last) < const Duration(milliseconds: 700)) {
    return Future<T?>.value();
  }
  _lastPush = now;
  return Navigator.of(context).push(route);
}
