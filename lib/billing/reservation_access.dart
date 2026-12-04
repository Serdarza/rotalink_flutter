import 'package:flutter/foundation.dart' show kDebugMode;

import 'free_reservation_quota.dart';
import 'premium_account_bridge.dart';
import 'premium_presentation.dart';
import 'pro_service.dart';

/// Hazır Başvuru & Rezervasyon Asistanı erişim kontrolü.
///
/// - Mevcut Gümüş, Altın ve Platin paketlerde (ve eski/hediye Pro'da) sınırsızdır.
/// - Ücretsiz kullanıcılar admin panelinde tanımlanan ücretsiz hak kadar tesiste
///   ([FreeReservationQuota]) deneyebilir.
abstract final class ReservationAccess {
  static const _forcePreview = bool.fromEnvironment('PRICE_PREVIEW');

  static bool get hasActivePaidPlan {
    final account = ServerPremiumAccountBridge.instance.account;
    if (account == null || account.plan == null) return false;
    return account.status == PremiumSubscriptionStatus.active ||
        account.status == PremiumSubscriptionStatus.renewalOff;
  }

  /// Sınırsız Pro / Premium erişimi var mı?
  static bool get unlocked =>
      (kDebugMode && !_forcePreview) ||
      ProService.instance.hasProAccess ||
      hasActivePaidPlan;

  /// Tek tesis: Pro/Premium veya ücretsiz hakla daha önce açılmışsa açık.
  static bool unlockedFor(String facilityId) =>
      unlocked || FreeReservationQuota.instance.contains(facilityId);

  /// Bu tesis için ücretsiz deneme hakkı kullanılabilir mi?
  static bool canTryFree(String facilityId) =>
      !unlockedFor(facilityId) && FreeReservationQuota.instance.remaining > 0;
}
