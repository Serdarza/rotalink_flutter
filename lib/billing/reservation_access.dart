import 'package:flutter/foundation.dart' show kDebugMode;

import 'free_reservation_quota.dart';
import 'premium_account_bridge.dart';
import 'premium_presentation.dart';
import 'pro_service.dart';

/// Hazır Başvuru & Rezervasyon Asistanı erişim kontrolü.
///
/// - Eski/hediye Pro ve Platin (sınırsız fiyat) abonelerinde sınırsızdır.
/// - Gümüş ve Altın abonelerinde hak sayısı admin panelindeki fiyat
///   görüntüleme hakkından (`account.priceUsage` / `PremiumRightsCatalog`) alınır.
/// - Ücretsiz kullanıcılar admin panelindeki ücretsiz hak kadar tesiste deneyebilir.
abstract final class ReservationAccess {
  static const _forcePreview = bool.fromEnvironment('PRICE_PREVIEW');

  static PremiumAccountSnapshot? get _activePaidAccount {
    final account = ServerPremiumAccountBridge.instance.account;
    if (account == null || account.plan == null) return null;
    if (account.status != PremiumSubscriptionStatus.active &&
        account.status != PremiumSubscriptionStatus.renewalOff) {
      return null;
    }
    return account;
  }

  static bool get hasActivePaidPlan => _activePaidAccount != null;

  /// Sınırsız erişim (debug, eski/hediye Pro veya sınırsız Platin).
  static bool get isUnlimited {
    if ((kDebugMode && !_forcePreview) || ProService.instance.hasProAccess) {
      return true;
    }
    final paid = _activePaidAccount;
    if (paid == null) return false;
    return FreeReservationQuota.instance.snapshotFor(paid).unlimited;
  }

  /// Geriye dönük uyumluluk: sınırsız erişim varsa true.
  static bool get unlocked => isUnlimited;

  /// Tek tesis daha önce açılmış mı (veya sınırsız erişim var mı)?
  static bool unlockedFor(String facilityId) {
    if (isUnlimited) return true;
    final paid = _activePaidAccount;
    if (paid != null) {
      return FreeReservationQuota.instance.containsInPeriod(paid, facilityId);
    }
    return FreeReservationQuota.instance.contains(facilityId);
  }

  /// Kalan başvuru hakkı (sınırsızsa `null`).
  static int? get remainingCount {
    if (isUnlimited) return null;
    final paid = _activePaidAccount;
    if (paid != null) {
      return FreeReservationQuota.instance.snapshotFor(paid).remaining;
    }
    return FreeReservationQuota.instance.remaining;
  }

  /// Toplam başvuru hakkı (sınırsızsa `null`).
  static int? get totalCount {
    if (isUnlimited) return null;
    final paid = _activePaidAccount;
    if (paid != null) {
      return FreeReservationQuota.instance.snapshotFor(paid).total;
    }
    return FreeReservationQuota.limit;
  }

  /// Tesisi mevcut hakla (paket veya ücretsiz) açar.
  static Future<bool> unlockWithQuota(String facilityId) {
    if (isUnlimited) return Future<bool>.value(true);
    final paid = _activePaidAccount;
    if (paid != null) {
      return FreeReservationQuota.instance.unlockForAccount(paid, facilityId);
    }
    return FreeReservationQuota.instance.unlock(facilityId);
  }
}
