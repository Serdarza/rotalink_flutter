import 'package:flutter/foundation.dart' show kDebugMode;

import 'premium_account_bridge.dart';
import 'premium_presentation.dart';
import 'pro_service.dart';

/// Hazır Başvuru & Rezervasyon Asistanı erişim kontrolü.
///
/// Mevcut Gümüş, Altın ve Platin paketlere (ve eski/hediye Pro erişimine)
/// dahildir; paket hak sayılarına müdahale etmez.
abstract final class ReservationAccess {
  static const _forcePreview = bool.fromEnvironment('PRICE_PREVIEW');

  static bool get hasActivePaidPlan {
    final account = ServerPremiumAccountBridge.instance.account;
    if (account == null || account.plan == null) return false;
    return account.status == PremiumSubscriptionStatus.active ||
        account.status == PremiumSubscriptionStatus.renewalOff;
  }

  /// Rezervasyon asistanı (hazır başvuru, kayıtlı profil, hatırlatıcı) açık mı?
  static bool get unlocked =>
      (kDebugMode && !_forcePreview) ||
      ProService.instance.hasProAccess ||
      hasActivePaidPlan;
}
