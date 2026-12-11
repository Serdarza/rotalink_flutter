import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, kDebugMode, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../models/guide_item.dart';
import '../services/network_service.dart';
import 'github_rehber_data_source.dart';
import 'rehber_local_cache.dart';
import 'rehber_sync_prefs.dart';

/// `rehberler.json` — özel rotalar, ücretsiz belediye hizmetleri ve kamu
/// imkânları rehberlerini yönetir; yerel önbellek + GitHub senkronu kullanır.
class GuideRepository {
  GuideRepository._();

  static final GuideRepository instance = GuideRepository._();

  static const _bundledAssetPath = 'assets/data/rehberler.json';

  List<GuideItem> _items = const [];

  /// Veri güncellendiğinde UI'ın yeniden çizilmesi için sürüm sayacı.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Future<void>? _readyInFlight;
  Future<void>? _syncInFlight;

  List<GuideItem> get allGuides => _items;

  /// Yalnızca aktif ve yayın tarihi aralığındaki (`yayinBaslangic`–`yayinBitis`)
  /// rehberleri döndürür.
  List<GuideItem> activeGuides({DateTime? now}) {
    final at = now ?? DateTime.now();
    return _items.where((g) => g.isVisibleAt(at)).toList(growable: false);
  }

  Future<void> ensureLocalDataReady() => _readyInFlight ??=
      _ensureLocalDataReady().whenComplete(() => _readyInFlight = null);

  Future<void> refresh() => _maybeSyncIfRemoteVersionChanged(force: true);

  Future<void> _ensureLocalDataReady() async {
    if (await RehberLocalCache.hasCache()) {
      await _loadFromLocalCache();
      if (_items.isEmpty) {
        await _loadBundledFallback();
      }
      unawaited(_maybeSyncIfRemoteVersionChanged());
      return;
    }
    await _loadBundledFallback();
    if (!await NetworkService.instance.isConnected()) return;
    unawaited(_downloadAndPersist());
  }

  @visibleForTesting
  void loadFromRawJsonForTest(String raw) {
    _applyDecoded(jsonDecode(raw));
  }

  @visibleForTesting
  void clearForTest() {
    _items = const [];
    revision.value += 1;
  }

  Future<void> _loadBundledFallback() async {
    try {
      final raw = await rootBundle.loadString(_bundledAssetPath);
      if (raw.trim().isEmpty) return;
      _applyDecoded(jsonDecode(raw));
    } catch (e) {
      _log('Gömülü rehber yedeği okunamadı: $e');
    }
  }

  Future<void> _loadFromLocalCache() async {
    try {
      final raw = await RehberLocalCache.readJson();
      if (raw == null) {
        _items = const [];
        return;
      }
      _applyDecoded(jsonDecode(raw));
    } catch (e, st) {
      _log('Yerel rehber önbelleği okunamadı: $e', st);
      _items = const [];
    }
  }

  Future<void> _maybeSyncIfRemoteVersionChanged({bool force = false}) {
    final inFlight = _syncInFlight;
    if (inFlight != null) return inFlight;
    return _syncInFlight = _syncBody(
      force: force,
    ).whenComplete(() => _syncInFlight = null);
  }

  Future<void> _syncBody({bool force = false}) async {
    if (!await NetworkService.instance.isConnected()) return;
    if (!force && !await RehberSyncPrefs.isCheckDue()) return;
    await RehberSyncPrefs.markVersionCheckCompleted();

    final remoteVersion = await GithubRehberDataSource.fetchRemoteVersion();
    if (remoteVersion == null) return;
    final localVersion = await RehberSyncPrefs.getLocalVersion();
    if (!force && localVersion == remoteVersion) {
      _log('Rehber verisi güncel; indirme yok.');
      return;
    }
    await _downloadAndPersist(expectedVersion: remoteVersion);
  }

  Future<void> _downloadAndPersist({String? expectedVersion}) async {
    try {
      if (!await NetworkService.instance.isConnected()) return;
      final json = await GithubRehberDataSource.fetchFromGitHub();
      if (json == null) return;
      final decoded = jsonDecode(json);
      final parsed = GuideItem.parseListFromRoot(decoded);
      if (parsed.isEmpty) return;
      await RehberLocalCache.writeJson(json);
      _items = parsed;
      revision.value += 1;
      final version =
          expectedVersion ?? await GithubRehberDataSource.fetchRemoteVersion();
      if (version != null) {
        await RehberSyncPrefs.setLocalVersion(version);
      }
    } catch (e, st) {
      _log('Rehber verisi indirilemedi: $e', st);
    }
  }

  void _applyDecoded(dynamic decoded) {
    _items = GuideItem.parseListFromRoot(decoded);
    revision.value += 1;
  }

  static void _log(String message, [StackTrace? st]) {
    debugPrint('[GuideRepository] $message');
    if (kDebugMode && st != null) debugPrint(st.toString());
  }
}
