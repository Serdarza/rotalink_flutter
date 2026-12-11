import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// Rehberler için yerel kaydetme ve "Faydalı Buldum" durumlarını saklar.
class GuideEngagementStore {
  GuideEngagementStore._();

  static final GuideEngagementStore instance = GuideEngagementStore._();

  static const _kSavedKey = 'rotalink_saved_guides';
  static const _kLikedKey = 'rotalink_liked_guides';

  final ValueNotifier<Set<String>> savedIds = ValueNotifier<Set<String>>(
    const {},
  );
  final ValueNotifier<Set<String>> likedIds = ValueNotifier<Set<String>>(
    const {},
  );

  bool _loaded = false;
  Future<void>? _loadInFlight;

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    return _loadInFlight ??= _loadBody().whenComplete(
      () => _loadInFlight = null,
    );
  }

  Future<void> _loadBody() async {
    final p = await SharedPreferences.getInstance();
    savedIds.value = Set<String>.unmodifiable(
      p.getStringList(_kSavedKey) ?? const [],
    );
    likedIds.value = Set<String>.unmodifiable(
      p.getStringList(_kLikedKey) ?? const [],
    );
    _loaded = true;
  }

  bool isSaved(String id) => savedIds.value.contains(id);

  bool isLiked(String id) => likedIds.value.contains(id);

  Future<void> toggleSaved(String id) async {
    await ensureLoaded();
    final next = Set<String>.from(savedIds.value);
    if (!next.add(id)) next.remove(id);
    savedIds.value = Set<String>.unmodifiable(next);
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kSavedKey, next.toList(growable: false));
  }

  Future<void> toggleLiked(String id) async {
    await ensureLoaded();
    final next = Set<String>.from(likedIds.value);
    if (!next.add(id)) next.remove(id);
    likedIds.value = Set<String>.unmodifiable(next);
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kLikedKey, next.toList(growable: false));
  }

  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _loadInFlight = null;
    savedIds.value = const {};
    likedIds.value = const {};
  }
}
