import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'premium_presentation.dart';

/// Ücretsiz ve paketli (Gümüş / Altın / Platin) kullanıcılar için
/// Başvuru / Rezervasyon Asistanı hak takibi.
///
/// Hak sayıları admin panelindeki fiyat görüntüleme haklarından
/// (`PremiumRightsCatalog` / `account.priceUsage`) alınır.
/// Aynı tesis dönem içinde yeniden hak düşmez.
class FreeReservationQuota {
  FreeReservationQuota._();
  static final FreeReservationQuota instance = FreeReservationQuota._();

  static int _serverLimit = 1;
  static int get limit => _serverLimit;

  static const String _keyFacilities = 'rotalink_free_reservation_facilities';
  static const String _keyPeriodMap = 'rotalink_paid_reservation_periods_v1';

  /// Admin panelindeki ücretsiz hak sayısı. Uygulama güncellemesi gerekmez.
  void applyServerLimit(int value) {
    if (value < 0 || value > 100) return;
    _serverLimit = value;
    unlockedIds.value = List.unmodifiable(unlockedIds.value);
  }

  /// Ücretsiz açılmış tesislerin `Misafirhane.stableFacilityId` değerleri.
  /// Değiştiğinde hem kartlar hem Pro ekranındaki kullanım özeti yenilenir.
  final ValueNotifier<List<String>> unlockedIds =
      ValueNotifier<List<String>>(const []);

  /// Dönem anahtarı → o dönemde açılmış tesis ID listesi (Gümüş / Altın).
  final Map<String, List<String>> _paidByPeriod = {};

  Future<void>? _loading;

  int get remaining => (limit - unlockedIds.value.length).clamp(0, limit);

  bool contains(String facilityId) => unlockedIds.value.contains(facilityId);

  Future<void> initialize() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawPeriods = prefs.getString(_keyPeriodMap);
      if (rawPeriods != null && rawPeriods.isNotEmpty) {
        final decoded = jsonDecode(rawPeriods);
        if (decoded is Map) {
          _paidByPeriod.clear();
          decoded.forEach((k, v) {
            if (k is String && v is List) {
              _paidByPeriod[k] = [
                for (final item in v)
                  if (item is String && item.isNotEmpty) item,
              ];
            }
          });
        }
      }
      unlockedIds.value = List.unmodifiable(
        prefs.getStringList(_keyFacilities) ?? const <String>[],
      );
    } catch (e) {
      debugPrint('[Pro] rezervasyon hakları okunamadı: $e');
    }
  }

  /// Hesap için dönem anahtarı (dönem yenilenince sayaç sıfırlanır).
  static String periodKeyFor(PremiumAccountSnapshot account) {
    final plan = account.plan?.productId ?? 'free';
    final end = account.periodEndsAt;
    if (end != null) {
      final utc = end.toUtc();
      return '$plan:${utc.year}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';
    }
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    return '$plan:${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  List<String> _idsForPeriod(String periodKey) =>
      _paidByPeriod[periodKey] ?? const [];

  bool containsInPeriod(PremiumAccountSnapshot account, String facilityId) =>
      _idsForPeriod(periodKeyFor(account)).contains(facilityId);

  /// Admin panelindeki fiyat hakkına göre bu hesap için [PremiumQuotaSnapshot] üretir.
  PremiumQuotaSnapshot snapshotFor(PremiumAccountSnapshot account) {
    final activePaid =
        account.plan != null &&
        (account.status == PremiumSubscriptionStatus.active ||
            account.status == PremiumSubscriptionStatus.renewalOff);

    if (!activePaid) {
      final total = limit;
      final used = unlockedIds.value.length.clamp(0, total);
      return PremiumQuotaSnapshot(
        total: total,
        used: used,
        remaining: (total - used).clamp(0, total),
      );
    }

    final priceQuota = account.priceUsage;
    if (priceQuota?.unlimited == true) {
      return const PremiumQuotaSnapshot(
        total: 0,
        used: 0,
        remaining: 0,
        unlimited: true,
      );
    }

    final catalogPrices = PremiumRightsCatalog.instance
        .of(account.plan!)
        .priceViews;
    if (catalogPrices == null && priceQuota == null) {
      return const PremiumQuotaSnapshot(
        total: 0,
        used: 0,
        remaining: 0,
        unlimited: true,
      );
    }

    final total = priceQuota?.total ?? catalogPrices ?? 0;
    final used = _idsForPeriod(periodKeyFor(account)).length;
    return PremiumQuotaSnapshot(
      total: total,
      used: used,
      remaining: (total - used).clamp(0, total),
    );
  }

  /// Ücretsiz kullanıcı için tesisi açar.
  Future<bool> unlock(String facilityId) async {
    await initialize();
    if (contains(facilityId)) return true;
    if (remaining <= 0) return false;
    final ids = [...unlockedIds.value, facilityId];
    unlockedIds.value = List.unmodifiable(ids);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_keyFacilities, ids);
    } catch (e) {
      debugPrint('[Pro] ücretsiz rezervasyon hakkı kaydedilemedi: $e');
    }
    return true;
  }

  /// Aktif Gümüş / Altın / Platin abonesi için dönem hakkıyla tesisi açar.
  Future<bool> unlockForAccount(
    PremiumAccountSnapshot account,
    String facilityId,
  ) async {
    await initialize();
    final snap = snapshotFor(account);
    if (snap.unlimited) return true;
    final key = periodKeyFor(account);
    final current = _idsForPeriod(key);
    if (current.contains(facilityId)) return true;
    if (snap.remaining <= 0) return false;
    _paidByPeriod[key] = [...current, facilityId];
    // Dinleyicileri (ProScreen + kartlar) tetikle.
    unlockedIds.value = List.unmodifiable(unlockedIds.value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyPeriodMap, jsonEncode(_paidByPeriod));
    } catch (e) {
      debugPrint('[Pro] paket rezervasyon hakkı kaydedilemedi: $e');
    }
    return true;
  }

  @visibleForTesting
  void resetForTest({int serverLimit = 1}) {
    _serverLimit = serverLimit;
    _loading = null;
    _paidByPeriod.clear();
    unlockedIds.value = const [];
  }
}
