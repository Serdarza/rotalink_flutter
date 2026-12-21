import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, kDebugMode, kIsWeb, visibleForTesting;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/partner_deal.dart';
import '../services/network_service.dart';
import '../utils/text_encoding.dart';

/// İş birliği fotoğraflarını 30 gün cihaz diskinde saklayan özel önbellek.
/// Aynı görsel bir kez indirilir; sonraki açılışlarda internetten tekrar çekilmez.
class PartnerImageCacheManager extends CacheManager with ImageCacheManager {
  PartnerImageCacheManager._()
      : super(
          Config(
            'rotalink_partner_images_v1',
            stalePeriod: const Duration(days: 30),
            maxNrOfCacheObjects: 180,
          ),
        );

  static final PartnerImageCacheManager instance = PartnerImageCacheManager._();
}

/// İşletme başvurusu sonucu.
class PartnerApplicationResult {
  const PartnerApplicationResult({
    required this.ok,
    this.id,
    this.error,
  });

  final bool ok;
  final String? id;
  final String? error;
}

/// İşletmelere performans raporu sunmak için izlenen dönüşüm aksiyonları.
enum PartnerConversionEvent {
  view('view'),
  whatsapp('whatsapp'),
  phone('phone'),
  map('map'),
  codeCopy('code_copy'),
  web('web');

  const PartnerConversionEvent(this.key);
  final String key;
}

/// `isbirlikleri.json` yerel JSON önbelleği + soğuk açılış ETag senkronu +
/// Cloudflare R2 görsel ön yükleme + dönüşüm sayacı ve başvuru deposu.
class PartnerDealRepository {
  PartnerDealRepository._();

  static final PartnerDealRepository instance = PartnerDealRepository._();

  static final Uri remoteJsonUri = Uri.parse(
    'https://raw.githubusercontent.com/Serdarza/rotalink-data/refs/heads/main/isbirlikleri.json',
  );
  static final Uri applicationPostUri = Uri.parse(
    'https://admin.rotalink.tr/api/public/partner-application',
  );
  static final Uri metricEventPostUri = Uri.parse(
    'https://admin.rotalink.tr/api/public/partner-event',
  );

  static const _prefsJsonKey = 'rotalink_partner_deals_json_v1';
  static const _prefsEtagKey = 'rotalink_partner_deals_etag_v1';
  static const _prefsLastCheckKey = 'rotalink_partner_deals_last_check_v1';
  static const _checkCooldown = Duration(minutes: 15);
  static const _networkTimeout = Duration(seconds: 12);

  List<PartnerDeal> _items = const [];
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  final ValueNotifier<bool> syncing = ValueNotifier<bool>(false);
  final ValueNotifier<bool> initialLoading = ValueNotifier<bool>(false);

  final Set<String> _sessionRecordedViews = <String>{};
  bool _coldStartChecked = false;
  Future<void>? _readyInFlight;
  Future<void>? _syncInFlight;
  http.Client? _httpClientOverride;

  List<PartnerDeal> get allDeals => _items;

  List<PartnerDeal> activeDeals({DateTime? now}) {
    final at = now ?? DateTime.now();
    return _items.where((d) => d.isVisibleAt(at)).toList(growable: false);
  }

  List<PartnerDeal> vitrinDeals({DateTime? now}) =>
      activeDeals(now: now).where((d) => d.vitrinMi).toList(growable: false);

  Future<void> ensureLocalDataReady() => _readyInFlight ??=
      _ensureLocalDataReady().whenComplete(() => _readyInFlight = null);

  Future<void> refresh() => _maybeSyncIfRemoteChanged(force: true);

  @visibleForTesting
  void loadFromRawJsonForTest(String raw) {
    _coldStartChecked = true;
    initialLoading.value = false;
    _applyDecoded(jsonDecode(raw));
  }

  @visibleForTesting
  void clearForTest() {
    _items = const [];
    _httpClientOverride = null;
    _sessionRecordedViews.clear();
    _coldStartChecked = false;
    initialLoading.value = false;
    revision.value += 1;
  }

  @visibleForTesting
  void setHttpClientForTest(http.Client? client) {
    _httpClientOverride = client;
  }

  Future<void> _ensureLocalDataReady() async {
    var loadedFromCache = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedRaw = prefs.getString(_prefsJsonKey);
      if (cachedRaw != null && cachedRaw.trim().isNotEmpty) {
        _applyDecoded(jsonDecode(cachedRaw));
        loadedFromCache = _items.isNotEmpty;
      }
    } catch (e, st) {
      _log('Yerel iş birliği önbelleği okunamadı: $e', st);
    }

    if (!await _isOnline()) return;
    if (!loadedFromCache) {
      initialLoading.value = true;
    }
    unawaited(_maybeSyncIfRemoteChanged());
  }

  Future<void> _maybeSyncIfRemoteChanged({bool force = false}) {
    final inFlight = _syncInFlight;
    if (inFlight != null) return inFlight;
    return _syncInFlight = _syncBody(
      force: force,
    ).whenComplete(() => _syncInFlight = null);
  }

  Future<void> _syncBody({bool force = false}) async {
    if (!await _isOnline()) {
      initialLoading.value = false;
      return;
    }
    syncing.value = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Uygulama soğuk açılışında her zaman hafif (~200 B) ETag HEAD kontrolü
      // yapılır; böylece yeni eklenen vitrin fırsatı 6 saat beklemeden anında gelir.
      if (!force && _coldStartChecked) {
        final lastMs = prefs.getInt(_prefsLastCheckKey) ?? 0;
        if (lastMs > 0) {
          final elapsed = DateTime.now().millisecondsSinceEpoch - lastMs;
          if (elapsed >= 0 && elapsed < _checkCooldown.inMilliseconds) {
            return;
          }
        }
      }
      _coldStartChecked = true;
      await prefs.setInt(
        _prefsLastCheckKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      final client = _httpClientOverride ?? http.Client();
      final closeClient = _httpClientOverride == null;
      try {
        final localEtag = prefs.getString(_prefsEtagKey);
        String? remoteEtag;
        try {
          final headRes = await client
              .head(remoteJsonUri)
              .timeout(const Duration(seconds: 6));
          if (headRes.statusCode >= 200 && headRes.statusCode < 400) {
            remoteEtag =
                headRes.headers['etag'] ?? headRes.headers['last-modified'];
          }
        } catch (_) {
          // HEAD engellenirse doğrudan GET'e geç.
        }

        if (!force &&
            localEtag != null &&
            localEtag.isNotEmpty &&
            remoteEtag != null &&
            remoteEtag == localEtag &&
            _items.isNotEmpty) {
          _log('İş birliği verisi güncel (ETag eşleşti).');
          return;
        }

        final getRes = await client.get(remoteJsonUri).timeout(_networkTimeout);
        if (getRes.statusCode != 200) {
          _log('GitHub isbirlikleri.json HTTP ${getRes.statusCode}');
          return;
        }

        final body = responseText(getRes);
        final decoded = jsonDecode(body);
        final parsed = PartnerDeal.parseListFromRoot(decoded);
        await prefs.setString(_prefsJsonKey, body);
        final nextEtag =
            getRes.headers['etag'] ??
            getRes.headers['last-modified'] ??
            remoteEtag;
        if (nextEtag != null && nextEtag.isNotEmpty) {
          await prefs.setString(_prefsEtagKey, nextEtag);
        }
        _items = parsed;
        revision.value += 1;
        unawaited(_prewarmShowcaseImages(parsed));
      } finally {
        if (closeClient) client.close();
      }
    } catch (e, st) {
      _log('İş birliği senkronu başarısız: $e', st);
    } finally {
      syncing.value = false;
      initialLoading.value = false;
    }
  }

  Future<void> _prewarmShowcaseImages(List<PartnerDeal> deals) async {
    if (kIsWeb || _httpClientOverride != null) return;
    final urls = <String>[];
    for (final d in deals) {
      if (!d.isVisibleAt(DateTime.now())) continue;
      if (d.vitrinMi && d.primaryImageUrl != null) {
        urls.add(d.primaryImageUrl!);
      }
    }
    for (final url in urls.take(6)) {
      try {
        await PartnerImageCacheManager.instance.getSingleFile(url);
      } catch (_) {
        // Görsel ön belleğe alma sessizce atlanır; ekranda tekrar denenir.
      }
    }
  }

  /// Kullanıcı aksiyonunu (`view`, `whatsapp`, `phone`, `map`, `code_copy`, `web`)
  /// arka planda `admin.rotalink.tr`'ye bildirir; UI'ı bekletmez.
  Future<void> recordConversionEvent(
    String dealId,
    PartnerConversionEvent event,
  ) async {
    final cleanId = dealId.trim();
    if (cleanId.isEmpty) return;
    if (event == PartnerConversionEvent.view &&
        !_sessionRecordedViews.add(cleanId)) {
      return;
    }
    if (!await _isOnline()) return;

    final client = _httpClientOverride ?? http.Client();
    final closeClient = _httpClientOverride == null;
    try {
      await client
          .post(
            metricEventPostUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'dealId': cleanId,
              'event': event.key,
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // Metrik hatası kullanıcı deneyimini etkilemez.
    } finally {
      if (closeClient) client.close();
    }
  }

  Future<PartnerApplicationResult> submitApplication({
    required String businessName,
    required String il,
    String ilce = '',
    required PartnerCategory category,
    required String offerSummary,
    String contactName = '',
    required String phoneWhatsapp,
    String notes = '',
  }) async {
    if (!await _isOnline()) {
      return const PartnerApplicationResult(
        ok: false,
        error: 'İnternet bağlantısı yok. Bağlantıyı kontrol edip tekrar deneyin.',
      );
    }

    final client = _httpClientOverride ?? http.Client();
    final closeClient = _httpClientOverride == null;
    try {
      final res = await client
          .post(
            applicationPostUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'businessName': businessName.trim(),
              'il': il.trim(),
              'ilce': ilce.trim(),
              'category': category.key,
              'offerSummary': offerSummary.trim(),
              'contactName': contactName.trim(),
              'phoneWhatsapp': phoneWhatsapp.trim(),
              'notes': notes.trim(),
            }),
          )
          .timeout(_networkTimeout);

      Map<String, dynamic>? decoded;
      try {
        final raw = jsonDecode(responseText(res));
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {
        decoded = null;
      }

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return PartnerApplicationResult(
          ok: true,
          id: decoded?['id']?.toString(),
        );
      }

      return PartnerApplicationResult(
        ok: false,
        error:
            decoded?['error']?.toString() ??
            'Başvuru gönderilemedi (${res.statusCode}).',
      );
    } catch (_) {
      return const PartnerApplicationResult(
        ok: false,
        error: 'Sunucuya ulaşılamadı. Lütfen biraz sonra tekrar deneyin.',
      );
    } finally {
      if (closeClient) client.close();
    }
  }

  Future<bool> _isOnline() async {
    if (_httpClientOverride != null) return true;
    return NetworkService.instance.isConnected();
  }

  void _applyDecoded(dynamic decoded) {
    _items = PartnerDeal.parseListFromRoot(decoded);
    revision.value += 1;
  }

  static void _log(String message, [StackTrace? st]) {
    debugPrint('[PartnerDealRepository] $message');
    if (kDebugMode && st != null) debugPrint(st.toString());
  }
}
