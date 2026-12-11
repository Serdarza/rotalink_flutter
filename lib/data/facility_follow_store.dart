import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/facility_price_entry.dart';
import '../models/misafirhane.dart';
import '../utils/search_normalize.dart';
import 'facility_price_repository.dart';
import 'facility_reservation_repository.dart';
import 'kamp_repository.dart';

enum FollowedKind { facility, camp }

enum FollowToggleResult { followed, unfollowed, limitReached }

class FollowedItem {
  const FollowedItem({
    required this.id,
    required this.kind,
    required this.il,
    required this.ilce,
    required this.isim,
    required this.tip,
    required this.followedAtMs,
    this.priceSignature,
    this.reservationSignature,
    this.campSignature,
    this.lastUpdateSummary,
    this.lastUpdatedAtMs,
    this.hasUnreadUpdate = false,
  });

  final String id;
  final FollowedKind kind;
  final String il;
  final String ilce;
  final String isim;
  final String tip;
  final int followedAtMs;
  final String? priceSignature;
  final String? reservationSignature;
  final String? campSignature;
  final String? lastUpdateSummary;
  final int? lastUpdatedAtMs;
  final bool hasUnreadUpdate;

  FollowedItem copyWith({
    String? il,
    String? ilce,
    String? isim,
    String? tip,
    int? followedAtMs,
    String? priceSignature,
    bool clearPriceSignature = false,
    String? reservationSignature,
    bool clearReservationSignature = false,
    String? campSignature,
    bool clearCampSignature = false,
    String? lastUpdateSummary,
    bool clearLastUpdateSummary = false,
    int? lastUpdatedAtMs,
    bool clearLastUpdatedAtMs = false,
    bool? hasUnreadUpdate,
  }) {
    return FollowedItem(
      id: id,
      kind: kind,
      il: il ?? this.il,
      ilce: ilce ?? this.ilce,
      isim: isim ?? this.isim,
      tip: tip ?? this.tip,
      followedAtMs: followedAtMs ?? this.followedAtMs,
      priceSignature: clearPriceSignature
          ? null
          : (priceSignature ?? this.priceSignature),
      reservationSignature: clearReservationSignature
          ? null
          : (reservationSignature ?? this.reservationSignature),
      campSignature: clearCampSignature
          ? null
          : (campSignature ?? this.campSignature),
      lastUpdateSummary: clearLastUpdateSummary
          ? null
          : (lastUpdateSummary ?? this.lastUpdateSummary),
      lastUpdatedAtMs: clearLastUpdatedAtMs
          ? null
          : (lastUpdatedAtMs ?? this.lastUpdatedAtMs),
      hasUnreadUpdate: hasUnreadUpdate ?? this.hasUnreadUpdate,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'il': il,
    'ilce': ilce,
    'isim': isim,
    'tip': tip,
    'followedAtMs': followedAtMs,
    if (priceSignature != null) 'priceSignature': priceSignature,
    if (reservationSignature != null)
      'reservationSignature': reservationSignature,
    if (campSignature != null) 'campSignature': campSignature,
    if (lastUpdateSummary != null) 'lastUpdateSummary': lastUpdateSummary,
    if (lastUpdatedAtMs != null) 'lastUpdatedAtMs': lastUpdatedAtMs,
    if (hasUnreadUpdate) 'hasUnreadUpdate': true,
  };

  static FollowedItem? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    final id = (m['id'] ?? '').toString().trim();
    final kindName = (m['kind'] ?? '').toString().trim();
    final kind = kindName == FollowedKind.camp.name
        ? FollowedKind.camp
        : kindName == FollowedKind.facility.name
        ? FollowedKind.facility
        : null;
    final isim = (m['isim'] ?? '').toString().trim();
    final il = (m['il'] ?? '').toString().trim();
    if (id.isEmpty || kind == null || isim.isEmpty || il.isEmpty) return null;
    return FollowedItem(
      id: id,
      kind: kind,
      il: il,
      ilce: (m['ilce'] ?? '').toString().trim(),
      isim: isim,
      tip: (m['tip'] ?? '').toString().trim(),
      followedAtMs: (m['followedAtMs'] as num?)?.toInt() ?? 0,
      priceSignature: m['priceSignature'] as String?,
      reservationSignature: m['reservationSignature'] as String?,
      campSignature: m['campSignature'] as String?,
      lastUpdateSummary: m['lastUpdateSummary'] as String?,
      lastUpdatedAtMs: (m['lastUpdatedAtMs'] as num?)?.toInt(),
      hasUnreadUpdate: m['hasUnreadUpdate'] == true,
    );
  }
}

/// Takip edilen tesis ve kampları cihazda kalıcı olarak tutar ve
/// güncellemeleri tespit etmek için deterministik anlık imzalar üretir.
class FacilityFollowStore {
  FacilityFollowStore._();

  static final FacilityFollowStore instance = FacilityFollowStore._();

  static const prefsKey = 'rotalink_followed_items_v1';
  static const maxFollowed = 40;

  final ValueNotifier<Map<String, FollowedItem>> items =
      ValueNotifier<Map<String, FollowedItem>>(const {});
  final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);

  bool _loaded = false;
  Future<void>? _loadFlight;

  static String facilityId(Misafirhane m) => 'facility:${m.stableFacilityId}';

  static String campId(KampAlani k) {
    final trimmed = k.id.trim();
    if (trimmed.isNotEmpty) return 'camp:$trimmed';
    return 'camp:${normalizeForSearch(k.il)}\u0001${normalizeForSearch(k.ad)}';
  }

  static String facilityPriceSignature(FacilityPriceEntry? entry) {
    if (entry == null) return '';
    final ranges =
        entry.tarife
            ?.derivedRanges()
            .map((r) => '${r.label.trim()}:${r.min}-${r.max}')
            .join(',') ??
        '';
    final parts = [
      _norm(entry.fiyatSivil),
      _norm(entry.fiyatKamuPersoneli),
      _norm(entry.fiyatKurumPersoneli),
      _norm(entry.gecerlilik),
      _norm(entry.tarife?.guncelleme),
      _norm(entry.tarife?.donem),
      ranges,
    ];
    if (parts.every((p) => p.isEmpty)) return '';
    return parts.join('|');
  }

  static String facilityReservationSignature({
    required String rezervasyonUrl,
    required String eposta,
    required String eposta2,
    required String whatsapp,
  }) {
    final parts = [
      rezervasyonUrl.trim(),
      eposta.trim().toLowerCase(),
      eposta2.trim().toLowerCase(),
      whatsapp.trim(),
    ];
    if (parts.every((p) => p.isEmpty)) return '';
    return parts.join('|');
  }

  static String campSnapshotSignature(KampAlani camp) {
    return [
      camp.ucret.trim(),
      camp.fiyat?.toString() ?? '',
      camp.fiyatBirim?.trim() ?? '',
      camp.rezervasyon?.trim() ?? '',
      camp.telefon?.trim() ?? '',
      camp.web?.trim() ?? '',
      camp.dogrulama.trim(),
      camp.sonKontrol?.toIso8601String() ?? '',
    ].join('|');
  }

  static String _norm(String? v) => v == null ? '' : v.trim();

  static Map<String, FollowedItem> decodeFromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const {};
      final map = <String, FollowedItem>{};
      for (final entry in decoded) {
        final item = FollowedItem.fromJson(entry);
        if (item != null) {
          map[item.id] = item;
        }
      }
      return Map<String, FollowedItem>.unmodifiable(map);
    } catch (_) {
      return const {};
    }
  }

  static Future<void> writeToPrefs(
    SharedPreferences prefs,
    Map<String, FollowedItem> map,
  ) async {
    final list = map.values.map((e) => e.toJson()).toList();
    await prefs.setString(prefsKey, jsonEncode(list));
  }

  Future<void> ensureLoaded({SharedPreferences? prefs}) {
    if (_loaded && prefs == null) return Future.value();
    if (prefs != null) {
      return _loadFromPrefs(prefs);
    }
    return _loadFlight ??= _loadFromPrefs(null).whenComplete(
      () => _loadFlight = null,
    );
  }

  Future<void> _loadFromPrefs(SharedPreferences? provided) async {
    final prefs = provided ?? await SharedPreferences.getInstance();
    final map = decodeFromPrefs(prefs);
    _commitMemory(map);
    _loaded = true;
  }

  bool isFollowed(String id) => items.value.containsKey(id);

  FollowedItem? itemById(String id) => items.value[id];

  Future<FollowToggleResult> toggleFacility(
    Misafirhane facility, {
    SharedPreferences? prefs,
  }) async {
    await ensureLoaded(prefs: prefs);
    final id = facilityId(facility);
    final current = Map<String, FollowedItem>.from(items.value);
    if (current.containsKey(id)) {
      current.remove(id);
      await _persist(current, prefs: prefs);
      return FollowToggleResult.unfollowed;
    }
    if (current.length >= maxFollowed) {
      return FollowToggleResult.limitReached;
    }

    final priceRepo = FacilityPriceRepository.instance;
    final String? priceSig = priceRepo.isReady
        ? facilityPriceSignature(priceRepo.lookup(facility.il, facility.isim))
        : null;

    final rezRepo = FacilityReservationRepository.instance;
    final String? rezSig;
    if (rezRepo.count > 0) {
      final resolved = rezRepo.resolveFacility(facility);
      rezSig = facilityReservationSignature(
        rezervasyonUrl: resolved.rezervasyonUrl,
        eposta: resolved.eposta,
        eposta2: resolved.eposta2,
        whatsapp: resolved.whatsapp,
      );
    } else {
      rezSig = null;
    }

    current[id] = FollowedItem(
      id: id,
      kind: FollowedKind.facility,
      il: facility.il.trim(),
      ilce: facility.ilce.trim(),
      isim: facility.isim.trim(),
      tip: facility.tip.trim(),
      followedAtMs: DateTime.now().millisecondsSinceEpoch,
      priceSignature: priceSig,
      reservationSignature: rezSig,
    );
    await _persist(current, prefs: prefs);
    return FollowToggleResult.followed;
  }

  Future<FollowToggleResult> toggleCamp(
    KampAlani camp, {
    SharedPreferences? prefs,
  }) async {
    await ensureLoaded(prefs: prefs);
    final id = campId(camp);
    final current = Map<String, FollowedItem>.from(items.value);
    if (current.containsKey(id)) {
      current.remove(id);
      await _persist(current, prefs: prefs);
      return FollowToggleResult.unfollowed;
    }
    if (current.length >= maxFollowed) {
      return FollowToggleResult.limitReached;
    }

    current[id] = FollowedItem(
      id: id,
      kind: FollowedKind.camp,
      il: camp.il.trim(),
      ilce: (camp.ilce ?? '').trim(),
      isim: camp.ad.trim(),
      tip: camp.kampTuru.trim(),
      followedAtMs: DateTime.now().millisecondsSinceEpoch,
      campSignature: campSnapshotSignature(camp),
    );
    await _persist(current, prefs: prefs);
    return FollowToggleResult.followed;
  }

  Future<void> unfollow(String id, {SharedPreferences? prefs}) async {
    await ensureLoaded(prefs: prefs);
    if (!items.value.containsKey(id)) return;
    final current = Map<String, FollowedItem>.from(items.value)..remove(id);
    await _persist(current, prefs: prefs);
  }

  Future<void> markRead(String id, {SharedPreferences? prefs}) async {
    await ensureLoaded(prefs: prefs);
    final item = items.value[id];
    if (item == null || !item.hasUnreadUpdate) return;
    final current = Map<String, FollowedItem>.from(items.value);
    current[id] = item.copyWith(hasUnreadUpdate: false);
    await _persist(current, prefs: prefs);
  }

  Future<void> markAllRead({SharedPreferences? prefs}) async {
    await ensureLoaded(prefs: prefs);
    final hasAnyUnread = items.value.values.any((e) => e.hasUnreadUpdate);
    if (!hasAnyUnread) return;
    final current = <String, FollowedItem>{
      for (final entry in items.value.entries)
        entry.key: entry.value.hasUnreadUpdate
            ? entry.value.copyWith(hasUnreadUpdate: false)
            : entry.value,
    };
    await _persist(current, prefs: prefs);
  }

  Future<void> applyUpdates(
    Map<String, FollowedItem> nextMap, {
    SharedPreferences? prefs,
  }) async {
    await _persist(nextMap, prefs: prefs);
  }

  Future<void> _persist(
    Map<String, FollowedItem> nextMap, {
    SharedPreferences? prefs,
  }) async {
    final immutable = Map<String, FollowedItem>.unmodifiable(nextMap);
    _commitMemory(immutable);
    _loaded = true;
    final targetPrefs = prefs ?? await SharedPreferences.getInstance();
    await writeToPrefs(targetPrefs, immutable);
  }

  void _commitMemory(Map<String, FollowedItem> map) {
    items.value = map;
    unreadCount.value = map.values.where((e) => e.hasUnreadUpdate).length;
  }

  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _loadFlight = null;
    items.value = const {};
    unreadCount.value = 0;
  }
}
