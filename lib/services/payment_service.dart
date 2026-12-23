import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/vip_plans.dart';
import 'api_client.dart';
import 'vip_controller.dart';

enum PaymentCheck { paid, pending, failed, none }

/// Paiement VIP via SasPay.
///
/// 1. Le serveur crée une page de paiement SasPay et renvoie son adresse.
/// 2. L'app l'ouvre ; le client paie avec son mobile money ou sa carte.
/// 3. Au retour dans l'app, [checkPending] demande au serveur de vérifier :
///    si SasPay confirme, le VIP est activé sur le compte (et le parrain
///    éventuel reçoit sa commission). Le webhook SasPay fait de même si
///    le client ne revient pas dans l'app.
class PaymentService extends ChangeNotifier {
  static const _prefsKey = 'pending_checkout_session';

  bool _busy = false;
  bool get busy => _busy;

  Future<void> startCheckout(VipPlan plan) async {
    _busy = true;
    notifyListeners();
    try {
      final data = await callServer('/api/checkout', {'planId': plan.id});
      final sessionId = data['sessionId'] as String?;
      final url = data['checkoutUrl'] as String?;
      if (sessionId == null || url == null) {
        throw const ApiException('Paiement indisponible pour le moment.');
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, sessionId);
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened) throw const ApiException("Impossible d'ouvrir la page de paiement.");
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> hasPending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsKey) != null;
  }

  /// Vérifie le dernier paiement lancé depuis ce téléphone.
  Future<PaymentCheck> checkPending() async {
    final prefs = await SharedPreferences.getInstance();
    final sessionId = prefs.getString(_prefsKey);
    if (sessionId == null) return PaymentCheck.none;

    final data = await callServer('/api/order-status', {'sessionId': sessionId});
    switch (data['status']) {
      case 'paid':
        await prefs.remove(_prefsKey);
        await vipController.refresh();
        return PaymentCheck.paid;
      case 'expired':
      case 'failed':
      case 'unknown':
        await prefs.remove(_prefsKey);
        return PaymentCheck.failed;
      default:
        return PaymentCheck.pending;
    }
  }
}

final paymentService = PaymentService();
