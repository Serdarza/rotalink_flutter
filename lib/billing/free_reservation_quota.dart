import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pro olmayan kullanıcı admin panelinde tanımlanan [limit] kadar tesisin
/// Başvuru / Rezervasyon Asistanını ücretsiz açabilir.
///
/// Açılan tesisler kalıcıdır; aynı tesise yeniden girildiğinde ek hak düşmez.
class FreeReservationQuota {
  FreeReservationQuota._();
  static final FreeReservationQuota instance = FreeReservationQuota._();

  static int _serverLimit = 1;
  static int get limit => _serverLimit;

  static const String _keyFacilities = 'rotalink_free_reservation_facilities';

  /// Admin panelindeki ücretsiz rezervasyon hakkı. Uygulama güncellemesi gerekmez.
  void applyServerLimit(int value) {
    if (value < 0 || value > 100) return;
    _serverLimit = value;
    unlockedIds.value = List.unmodifiable(unlockedIds.value);
  }

  /// Ücretsiz açılmış tesislerin `Misafirhane.stableFacilityId` değerleri.
  final ValueNotifier<List<String>> unlockedIds =
      ValueNotifier<List<String>>(const []);

  Future<void>? _loading;

  int get remaining => (limit - unlockedIds.value.length).clamp(0, limit);

  bool contains(String facilityId) => unlockedIds.value.contains(facilityId);

  Future<void> initialize() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      unlockedIds.value = List.unmodifiable(
        prefs.getStringList(_keyFacilities) ?? const <String>[],
      );
    } catch (e) {
      debugPrint('[Pro] ücretsiz rezervasyon hakları okunamadı: $e');
    }
  }

  /// Tesisi ücretsiz hakla açar; başarıda `true`, hak yoksa `false` döner.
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

  @visibleForTesting
  void resetForTest({int serverLimit = 1}) {
    _serverLimit = serverLimit;
    _loading = null;
    unlockedIds.value = const [];
  }
}
