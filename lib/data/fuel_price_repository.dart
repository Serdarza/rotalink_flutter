import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/network_service.dart';

/// Kullanıcının seçebileceği araç yakıt türleri.
enum FuelType {
  benzin,
  motorin,
  lpg,
  elektrik;

  String get id => name;

  String get label => switch (this) {
    FuelType.benzin => 'Benzin',
    FuelType.motorin => 'Motorin',
    FuelType.lpg => 'LPG',
    FuelType.elektrik => 'Elektrikli',
  };

  /// Birim gösterimi (`L` veya `kWh`).
  String get unit => this == FuelType.elektrik ? 'kWh' : 'L';

  /// Ortalama binek araç tüketimi (100 km başına L veya kWh).
  double get defaultConsumptionPer100Km => switch (this) {
    FuelType.benzin => 7.0,
    FuelType.motorin => 5.8,
    FuelType.lpg => 9.5,
    FuelType.elektrik => 18.0,
  };

  double get minConsumption => switch (this) {
    FuelType.benzin => 4.0,
    FuelType.motorin => 3.5,
    FuelType.lpg => 6.0,
    FuelType.elektrik => 11.0,
  };

  double get maxConsumption => switch (this) {
    FuelType.benzin => 15.0,
    FuelType.motorin => 13.0,
    FuelType.lpg => 18.0,
    FuelType.elektrik => 30.0,
  };

  static FuelType fromId(String? raw) {
    for (final v in FuelType.values) {
      if (v.name == raw) return v;
    }
    return FuelType.benzin;
  }
}

/// `rotalink-data/yakit_fiyatlari.json` dosyasından senkronlanan güncel pompa fiyatları.
class FuelPricesSnapshot {
  const FuelPricesSnapshot({
    required this.guncelleme,
    required this.kaynak,
    required this.benzin,
    required this.motorin,
    required this.lpg,
    required this.elektrikKwh,
  });

  /// Çevrimdışı / ilk açılış yedeği (gerçek pompa referansı).
  static const FuelPricesSnapshot fallback = FuelPricesSnapshot(
    guncelleme: '2026-12-14',
    kaynak: 'Opet & Petrol Ofisi (Ankara ref.)',
    benzin: 75.86,
    motorin: 86.96,
    lpg: 46.59,
    elektrikKwh: 12.50,
  );

  final String guncelleme;
  final String kaynak;
  final double benzin;
  final double motorin;
  final double lpg;
  final double elektrikKwh;

  double unitPriceFor(FuelType type) => switch (type) {
    FuelType.benzin => benzin,
    FuelType.motorin => motorin,
    FuelType.lpg => lpg,
    FuelType.elektrik => elektrikKwh,
  };

  static double? _validPrice(dynamic raw, double min, double max) {
    final val = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (val == null || !val.isFinite || val < min || val > max) return null;
    return val;
  }

  static FuelPricesSnapshot? tryParseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final benzin = _validPrice(decoded['benzin'], 20, 500);
      final motorin = _validPrice(decoded['motorin'], 20, 500);
      final lpg = _validPrice(decoded['lpg'], 10, 300);
      final elektrik =
          _validPrice(decoded['elektrik_kwh'], 2, 100) ?? fallback.elektrikKwh;
      if (benzin == null || motorin == null || lpg == null) return null;
      return FuelPricesSnapshot(
        guncelleme: (decoded['guncelleme'] as String?)?.trim() ?? '',
        kaynak: (decoded['kaynak'] as String?)?.trim() ?? '',
        benzin: benzin,
        motorin: motorin,
        lpg: lpg,
        elektrikKwh: elektrik,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Kullanıcının araç yakıt tercihleri (cihazda saklanır).
class FuelUserSettings {
  const FuelUserSettings({
    this.fuelType = FuelType.benzin,
    this.consumptionPer100Km = 7.0,
    this.customUnitPrice,
  });

  final FuelType fuelType;
  final double consumptionPer100Km;

  /// Kullanıcı elle pompa fiyatı girerse otomatik fiyat yerine bu kullanılır.
  final double? customUnitPrice;

  FuelUserSettings copyWith({
    FuelType? fuelType,
    double? consumptionPer100Km,
    double? customUnitPrice,
    bool clearCustomUnitPrice = false,
  }) {
    return FuelUserSettings(
      fuelType: fuelType ?? this.fuelType,
      consumptionPer100Km: consumptionPer100Km ?? this.consumptionPer100Km,
      customUnitPrice: clearCustomUnitPrice
          ? null
          : (customUnitPrice ?? this.customUnitPrice),
    );
  }
}

/// Günlük GitHub Actions ile güncellenen `yakit_fiyatlari.json` verisini
/// önbellekli olarak çeken ve kullanıcının yakıt ayarlarını yöneten depo.
class FuelPriceRepository {
  FuelPriceRepository._();

  static final FuelPriceRepository instance = FuelPriceRepository._();

  static final Uri remoteUri = Uri.parse(
    'https://raw.githubusercontent.com/Serdarza/rotalink-data/refs/heads/main/yakit_fiyatlari.json',
  );

  static const _prefCachedJson = 'rotalink_fuel_prices_json_v1';
  static const _prefLastSyncMs = 'rotalink_fuel_prices_sync_ms_v1';
  static const _prefFuelType = 'rotalink_fuel_user_type_v1';
  static const _prefConsumption = 'rotalink_fuel_user_consumption_v1';
  static const _prefCustomPrice = 'rotalink_fuel_user_custom_price_v1';
  static const _syncInterval = Duration(hours: 12);

  final ValueNotifier<FuelPricesSnapshot> prices =
      ValueNotifier<FuelPricesSnapshot>(FuelPricesSnapshot.fallback);

  final ValueNotifier<FuelUserSettings> userSettings =
      ValueNotifier<FuelUserSettings>(const FuelUserSettings());

  Future<void>? _loadFuture;
  bool _loadedFromPrefs = false;

  /// Geçerli birim fiyat (kullanıcı elle girdiyse o, yoksa güncel otomatik fiyat).
  double effectiveUnitPrice([FuelType? type]) {
    final settings = userSettings.value;
    final target = type ?? settings.fuelType;
    if (type == null &&
        settings.customUnitPrice != null &&
        settings.customUnitPrice! > 0) {
      return settings.customUnitPrice!;
    }
    return prices.value.unitPriceFor(target);
  }

  /// Geçerli tahmini yakıt maliyeti (TL / km).
  double effectiveTlPerKm() {
    final s = userSettings.value;
    return (s.consumptionPer100Km / 100.0) * effectiveUnitPrice();
  }

  /// Tercihleri ve önbelleği yükler; önbellek eskiyse arka planda günceller.
  Future<void> ensureLoaded() =>
      _loadFuture ??= _load().whenComplete(() => _loadFuture = null);

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    if (!_loadedFromPrefs) {
      _loadedFromPrefs = true;

      final cachedJson = prefs.getString(_prefCachedJson);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final parsed = FuelPricesSnapshot.tryParseJson(cachedJson);
        if (parsed != null) {
          prices.value = parsed;
        }
      }

      final type = FuelType.fromId(prefs.getString(_prefFuelType));
      final savedCons = prefs.getDouble(_prefConsumption);
      final consumption = (savedCons != null && savedCons > 0)
          ? savedCons.clamp(type.minConsumption, type.maxConsumption)
          : type.defaultConsumptionPer100Km;
      final customPrice = prefs.getDouble(_prefCustomPrice);
      userSettings.value = FuelUserSettings(
        fuelType: type,
        consumptionPer100Km: consumption,
        customUnitPrice: (customPrice != null && customPrice > 0)
            ? customPrice
            : null,
      );
    }

    final lastSyncMs = prefs.getInt(_prefLastSyncMs) ?? 0;
    final stale =
        DateTime.now().millisecondsSinceEpoch - lastSyncMs >=
        _syncInterval.inMilliseconds;
    if (stale) {
      unawaited(refresh());
    }
  }

  /// GitHub `yakit_fiyatlari.json` dosyasını uzaktan yeniler.
  Future<bool> refresh() async {
    try {
      if (!await NetworkService.instance.isConnected()) return false;
      final resp = await http
          .get(remoteUri)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return false;
      final body = utf8.decode(resp.bodyBytes);
      final parsed = FuelPricesSnapshot.tryParseJson(body);
      if (parsed == null) return false;
      prices.value = parsed;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefCachedJson, body);
      await prefs.setInt(
        _prefLastSyncMs,
        DateTime.now().millisecondsSinceEpoch,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Kullanıcının yakıt türü, tüketim ve isteğe bağlı özel fiyat ayarını kaydeder.
  Future<void> updateUserSettings(FuelUserSettings next) async {
    userSettings.value = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefFuelType, next.fuelType.id);
    await prefs.setDouble(_prefConsumption, next.consumptionPer100Km);
    if (next.customUnitPrice != null && next.customUnitPrice! > 0) {
      await prefs.setDouble(_prefCustomPrice, next.customUnitPrice!);
    } else {
      await prefs.remove(_prefCustomPrice);
    }
  }

  /// Test ve önizleme için doğrudan JSON uygular.
  bool applyJsonString(String raw) {
    final parsed = FuelPricesSnapshot.tryParseJson(raw);
    if (parsed == null) return false;
    prices.value = parsed;
    return true;
  }

  @visibleForTesting
  void resetForTest() {
    _loadedFromPrefs = false;
    _loadFuture = null;
    prices.value = FuelPricesSnapshot.fallback;
    userSettings.value = const FuelUserSettings();
  }
}
