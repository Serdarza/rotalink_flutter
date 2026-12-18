import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/misafirhane.dart';
import 'review_repository.dart';
import 'view_counter_service.dart';

class StayTagOption {
  const StayTagOption({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;

  static const int maxSelectionsPerFacility = 3;

  static const List<StayTagOption> all = [
    StayTagOption(
      id: 'temiz',
      label: 'Temiz oda',
      icon: Icons.cleaning_services_rounded,
    ),
    StayTagOption(
      id: 'kahvalti',
      label: 'Kahvaltı iyi',
      icon: Icons.free_breakfast_rounded,
    ),
    StayTagOption(
      id: 'otopark',
      label: 'Otopark var',
      icon: Icons.local_parking_rounded,
    ),
    StayTagOption(
      id: 'merkezi',
      label: 'Merkezi konum',
      icon: Icons.location_on_rounded,
    ),
    StayTagOption(
      id: 'sessiz',
      label: 'Sessiz ortam',
      icon: Icons.volume_off_rounded,
    ),
    StayTagOption(
      id: 'aile',
      label: 'Aileye uygun',
      icon: Icons.family_restroom_rounded,
    ),
    StayTagOption(
      id: 'wifi',
      label: 'Wi-Fi iyi',
      icon: Icons.wifi_rounded,
    ),
    StayTagOption(
      id: 'fp',
      label: 'Fiyat/Performans',
      icon: Icons.account_balance_wallet_outlined,
    ),
  ];

  static StayTagOption? byId(String id) {
    for (final tag in all) {
      if (tag.id == id) return tag;
    }
    return null;
  }
}

class FacilityStayTagSnapshot {
  const FacilityStayTagSnapshot({
    required this.counts,
    required this.userVoted,
  });

  const FacilityStayTagSnapshot.empty()
    : counts = const {},
      userVoted = const {};

  final Map<String, int> counts;
  final Set<String> userVoted;

  int get nonZeroTagCount {
    var total = 0;
    for (final tag in StayTagOption.all) {
      if ((counts[tag.id] ?? 0) > 0) total++;
    }
    return total;
  }

  List<({StayTagOption tag, int count})> topTags({int limit = 3}) {
    final items = <({StayTagOption tag, int count, int order})>[];
    for (var i = 0; i < StayTagOption.all.length; i++) {
      final tag = StayTagOption.all[i];
      final count = counts[tag.id] ?? 0;
      if (count > 0) {
        items.add((tag: tag, count: count, order: i));
      }
    }
    items.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.order.compareTo(b.order);
    });
    return [
      for (final entry in items.take(limit))
        (tag: entry.tag, count: entry.count),
    ];
  }
}

/// 5 saniyelik "Tek Dokunuşlu Kalış Etiketleri" verisi.
///
/// Üyelik gerektirmez; cihazın verdiği oylar [SharedPreferences] üzerinde saklanır
/// ve toplam sayaçlar [ViewCounterService.collection] (`facilityViews`) altında
/// `staytag_<tesis>_<etiket>` belgelerinde `FieldValue.increment(1)` ile tutulur.
class FacilityStayTagService {
  FacilityStayTagService._();

  static final FacilityStayTagService instance = FacilityStayTagService._();

  static const String _prefsKey = 'rotalink_stay_tags_votes_v1';

  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  Map<String, Set<String>> _localVotes = <String, Set<String>>{};
  bool _prefsLoaded = false;
  Future<void>? _prefsFlight;

  final Map<String, Map<String, int>> _remoteCache =
      <String, Map<String, int>>{};
  final Map<String, Future<FacilityStayTagSnapshot>> _inFlight =
      <String, Future<FacilityStayTagSnapshot>>{};

  static String facilityKey(Misafirhane m) {
    final name = m.isim.trim();
    if (name.isEmpty) return '';
    final raw = '${m.il.trim()}\u0001$name';
    var sanitized = ReviewRepository.sanitizeFacilityId(raw);
    if (sanitized.length > 160) sanitized = sanitized.substring(0, 160);
    return sanitized;
  }

  static String docIdFor(String facKey, String tagId) {
    final combined = 'staytag_${facKey}_$tagId';
    return combined.length > 200 ? combined.substring(0, 200) : combined;
  }

  Future<void> _ensurePrefsLoaded({SharedPreferences? prefs}) {
    if (_prefsLoaded && prefs == null) return Future.value();
    if (prefs != null) return _readPrefs(prefs);
    return _prefsFlight ??= _readPrefs(null).whenComplete(
      () => _prefsFlight = null,
    );
  }

  Future<void> _readPrefs(SharedPreferences? provided) async {
    try {
      final p = provided ?? await SharedPreferences.getInstance();
      final raw = p.getString(_prefsKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = <String, Set<String>>{};
          decoded.forEach((key, value) {
            if (value is List) {
              final ids = value
                  .map((e) => e.toString())
                  .where((id) => StayTagOption.byId(id) != null)
                  .toSet();
              if (ids.isNotEmpty) {
                parsed[key.toString()] = ids;
              }
            }
          });
          _localVotes = parsed;
        }
      }
    } catch (_) {
      _localVotes = <String, Set<String>>{};
    }
    _prefsLoaded = true;
  }

  Future<void> _writePrefs({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final encoded = <String, List<String>>{
      for (final entry in _localVotes.entries)
        if (entry.value.isNotEmpty) entry.key: entry.value.toList(),
    };
    await p.setString(_prefsKey, jsonEncode(encoded));
  }

  FacilityStayTagSnapshot cachedSnapshot(Misafirhane m) {
    final key = facilityKey(m);
    if (key.isEmpty) return const FacilityStayTagSnapshot.empty();
    return _buildSnapshot(key);
  }

  FacilityStayTagSnapshot _buildSnapshot(String key) {
    final voted = Set<String>.unmodifiable(_localVotes[key] ?? const <String>{});
    final remote = _remoteCache[key] ?? const <String, int>{};
    final merged = <String, int>{};
    for (final tag in StayTagOption.all) {
      final remoteVal = math.max(0, remote[tag.id] ?? 0);
      final localFloor = voted.contains(tag.id) ? 1 : 0;
      final total = math.max(remoteVal, localFloor);
      if (total > 0) merged[tag.id] = total;
    }
    return FacilityStayTagSnapshot(
      counts: Map<String, int>.unmodifiable(merged),
      userVoted: voted,
    );
  }

  Future<FacilityStayTagSnapshot> loadForFacility(
    Misafirhane m, {
    SharedPreferences? prefs,
  }) async {
    final key = facilityKey(m);
    if (key.isEmpty) return const FacilityStayTagSnapshot.empty();
    await _ensurePrefsLoaded(prefs: prefs);
    if (_remoteCache.containsKey(key)) {
      return _buildSnapshot(key);
    }
    return _inFlight[key] ??= _fetchRemoteCounts(key);
  }

  Future<FacilityStayTagSnapshot> _fetchRemoteCounts(String key) async {
    try {
      final col = FirebaseFirestore.instance.collection(
        ViewCounterService.collection,
      );
      final futures = [
        for (final tag in StayTagOption.all)
          col.doc(docIdFor(key, tag.id)).get().then((snap) {
            final count = (snap.data()?['count'] as num?)?.toInt() ?? 0;
            return MapEntry(tag.id, math.max(0, count));
          }),
      ];
      final entries = await Future.wait(futures);
      _remoteCache[key] = Map<String, int>.fromEntries(entries);
      changes.value++;
    } catch (e) {
      debugPrint('StayTag read: $e');
    } finally {
      _inFlight.remove(key);
    }
    return _buildSnapshot(key);
  }

  /// Kullanıcının seçtiği yeni etiketleri cihazda ve Firestore'da kaydeder.
  Future<FacilityStayTagSnapshot> submitNewTags(
    Misafirhane m,
    Set<String> selectedTagIds, {
    SharedPreferences? prefs,
    Future<void> Function(String docId)? remoteIncrementForTest,
  }) async {
    final key = facilityKey(m);
    if (key.isEmpty) return const FacilityStayTagSnapshot.empty();
    await _ensurePrefsLoaded(prefs: prefs);

    final alreadyVoted = Set<String>.from(
      _localVotes[key] ?? const <String>{},
    );
    final remainingQuota = math.max(
      0,
      StayTagOption.maxSelectionsPerFacility - alreadyVoted.length,
    );
    if (remainingQuota == 0) {
      return _buildSnapshot(key);
    }

    final validNew = <String>[];
    for (final tag in StayTagOption.all) {
      if (selectedTagIds.contains(tag.id) &&
          !alreadyVoted.contains(tag.id)) {
        validNew.add(tag.id);
        if (validNew.length >= remainingQuota) break;
      }
    }

    if (validNew.isEmpty) {
      return _buildSnapshot(key);
    }

    alreadyVoted.addAll(validNew);
    _localVotes[key] = alreadyVoted;

    final cached = Map<String, int>.from(_remoteCache[key] ?? const {});
    for (final id in validNew) {
      cached[id] = (cached[id] ?? 0) + 1;
    }
    _remoteCache[key] = cached;

    await _writePrefs(prefs: prefs);
    changes.value++;

    for (final id in validNew) {
      final docId = docIdFor(key, id);
      if (remoteIncrementForTest != null) {
        await remoteIncrementForTest(docId);
      } else {
        unawaited(_incrementRemote(docId));
      }
    }
    return _buildSnapshot(key);
  }

  Future<void> _incrementRemote(String docId) async {
    try {
      await FirebaseFirestore.instance
          .collection(ViewCounterService.collection)
          .doc(docId)
          .set(<String, dynamic>{
            'count': FieldValue.increment(1),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('StayTag write: $e');
    }
  }

  @visibleForTesting
  void seedCountsForTest(Misafirhane m, Map<String, int> counts) {
    final key = facilityKey(m);
    if (key.isEmpty) return;
    _remoteCache[key] = Map<String, int>.from(counts);
    changes.value++;
  }

  @visibleForTesting
  void resetForTest() {
    _localVotes = <String, Set<String>>{};
    _prefsLoaded = false;
    _prefsFlight = null;
    _remoteCache.clear();
    _inFlight.clear();
    changes.value++;
  }
}
