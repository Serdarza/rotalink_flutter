import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, kDebugMode, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../models/misafirhane.dart';
import '../services/network_service.dart';
import '../services/reservation_message_builder.dart';
import '../utils/search_normalize.dart';
import 'github_rezervasyon_data_source.dart';
import 'rezervasyon_local_cache.dart';
import 'rezervasyon_sync_prefs.dart';

class FacilityReservationEntry {
  const FacilityReservationEntry({
    required this.il,
    required this.isim,
    this.rezervasyonUrl = '',
    this.eposta = '',
    this.eposta2 = '',
    this.whatsapp = '',
  });

  final String il;
  final String isim;
  final String rezervasyonUrl;
  final String eposta;
  final String eposta2;
  final String whatsapp;

  bool get hasAny =>
      rezervasyonUrl.isNotEmpty ||
      eposta.isNotEmpty ||
      eposta2.isNotEmpty ||
      whatsapp.isNotEmpty;

  static String matchKey(String il, String isim) =>
      '${normalizeForSearch(il)}\u0001${normalizeForSearch(isim)}';

  String get key => matchKey(il, isim);
}

/// `tesisler_rezervasyon.json` — il+isim ile online rezervasyon linki ve
/// kurumsal e-posta bilgisini [Misafirhane] üzerine birleştirir.
class FacilityReservationRepository {
  FacilityReservationRepository._();

  static final FacilityReservationRepository instance =
      FacilityReservationRepository._();

  static const _bundledAssetPath = 'assets/data/tesisler_rezervasyon.json';

  Map<String, FacilityReservationEntry> _byKey = const {};

  /// Overlay güncellendiğinde UI'ın yeniden çizilmesi için sürüm sayacı.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  int get count => _byKey.length;
  Future<void>? _readyInFlight;

  Future<void> ensureLocalDataReady() => _readyInFlight ??=
      _ensureLocalDataReady().whenComplete(() => _readyInFlight = null);

  Future<void> _ensureLocalDataReady() async {
    if (await RezervasyonLocalCache.hasCache()) {
      await _loadFromLocalCache();
      if (_byKey.isEmpty) {
        await _loadBundledFallback();
      }
      unawaited(_maybeSyncIfRemoteVersionChanged());
      return;
    }
    await _loadBundledFallback();
    if (!await NetworkService.instance.isConnected()) return;
    await _downloadAndPersist();
  }

  FacilityReservationEntry? lookup(String il, String isim) =>
      _byKey[FacilityReservationEntry.matchKey(il, isim)];

  /// Online rezervasyon, kurumsal e-posta veya (online yoksa) cep telefonu WhatsApp
  /// başvurusu olan tesislerde `true` döner.
  bool hasReservationFor(Misafirhane m) {
    final resolved = resolveFacility(m);
    if (!ReservationMessageBuilder.hasAnyStayAllowed(resolved)) return false;
    return resolved.hasOnlineReservation ||
        resolved.hasContactEmail ||
        resolved.hasWhatsAppReservation;
  }

  Misafirhane resolveFacility(Misafirhane m) {
    final e = lookup(m.il, m.isim);
    if (e == null) return m;
    final url = e.rezervasyonUrl.isNotEmpty ? e.rezervasyonUrl : m.rezervasyonUrl;
    final mail = e.eposta.isNotEmpty ? e.eposta : m.eposta;
    final mail2 = e.eposta2.isNotEmpty ? e.eposta2 : m.eposta2;
    final wa = e.whatsapp.isNotEmpty ? e.whatsapp : m.whatsapp;
    if (url == m.rezervasyonUrl &&
        mail == m.eposta &&
        mail2 == m.eposta2 &&
        wa == m.whatsapp) {
      return m;
    }
    return m.copyWithReservation(
      rezervasyonUrl: url,
      eposta: mail,
      eposta2: mail2,
      whatsapp: wa,
    );
  }

  /// Arka plan görevi veya harici yükleme için ham `tesisler_rezervasyon.json`
  /// içeriğini belleğe alır; mevcut önbellek akışını bozmaz.
  void applyJsonString(String raw) {
    _applyDecoded(jsonDecode(raw));
  }

  @visibleForTesting
  void loadFromRawJsonForTest(String raw) {
    _applyDecoded(jsonDecode(raw));
  }

  @visibleForTesting
  void clearForTest() {
    _byKey = const {};
    revision.value += 1;
  }

  Future<void> _loadBundledFallback() async {
    try {
      final raw = await rootBundle.loadString(_bundledAssetPath);
      if (raw.trim().isEmpty) return;
      _applyDecoded(jsonDecode(raw));
    } catch (e) {
      _log('Gömülü rezervasyon yedeği okunamadı: $e');
    }
  }

  Future<void> _maybeSyncIfRemoteVersionChanged() async {
    if (!await NetworkService.instance.isConnected()) return;
    if (!await RezervasyonSyncPrefs.isCheckDue()) return;
    await RezervasyonSyncPrefs.markVersionCheckCompleted();

    final remoteVersion = await GithubRezervasyonDataSource.fetchRemoteVersion();
    if (remoteVersion == null) return;
    final localVersion = await RezervasyonSyncPrefs.getLocalVersion();
    if (localVersion == remoteVersion) {
      _log('Rezervasyon verisi güncel; indirme yok.');
      return;
    }
    _log('Rezervasyon verisi güncellendi; indiriliyor.');
    await _downloadAndPersist(expectedVersion: remoteVersion);
  }

  Future<void> _loadFromLocalCache() async {
    try {
      final raw = await RezervasyonLocalCache.readJson();
      if (raw == null) {
        _byKey = const {};
        return;
      }
      _applyDecoded(jsonDecode(raw));
    } catch (e, st) {
      _log('Yerel rezervasyon önbelleği okunamadı: $e', st);
      _byKey = const {};
    }
  }

  Future<void> _downloadAndPersist({String? expectedVersion}) async {
    try {
      if (!await NetworkService.instance.isConnected()) return;
      final json = await GithubRezervasyonDataSource.fetchFromGitHub();
      if (json == null) return;
      final decoded = jsonDecode(json);
      await RezervasyonLocalCache.writeJson(json);
      _applyDecoded(decoded);
      final version =
          expectedVersion ??
          await GithubRezervasyonDataSource.fetchRemoteVersion();
      if (version != null) {
        await RezervasyonSyncPrefs.setLocalVersion(version);
      }
    } catch (e, st) {
      _log('Rezervasyon verisi indirilemedi: $e', st);
    }
  }

  void _applyDecoded(dynamic decoded) {
    final list = _extractList(decoded);
    if (list == null) return;
    final map = <String, FacilityReservationEntry>{};
    for (final item in list) {
      final entry = _parseEntry(item);
      if (entry != null && entry.hasAny) {
        map[entry.key] = entry;
      }
    }
    _byKey = Map<String, FacilityReservationEntry>.unmodifiable(map);
    revision.value += 1;
  }

  static List<dynamic>? _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      for (final key in const ['tesisler', 'rezervasyonlar', 'items', 'data']) {
        final v = decoded[key];
        if (v is List) return v;
      }
    }
    return null;
  }

  static FacilityReservationEntry? _parseEntry(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    final il = _str(m, const ['il', 'il_adi', 'province', 'sehir']);
    final isim = _str(m, const ['isim', 'tesis_adi', 'name', 'title']);
    if (il.isEmpty || isim.isEmpty) return null;
    final rawUrl = _str(m, const [
      'rezervasyonUrl',
      'rezervasyon_url',
      'reservation_url',
      'online_rezervasyon',
      'url',
    ]);
    final url = _sanitizeHttpUrl(rawUrl);
    final rawMail = _str(m, const ['eposta', 'e_posta', 'email', 'mail']);
    final mail = _sanitizeEmail(rawMail);
    final rawMail2 = _str(m, const [
      'eposta2',
      'e_posta_2',
      'email2',
      'resepsiyon_eposta',
    ]);
    final sanitized2 = _sanitizeEmail(rawMail2);
    final mail2 =
        sanitized2.isNotEmpty &&
            sanitized2.toLowerCase() != mail.toLowerCase()
        ? sanitized2
        : '';
    final rawWa = _str(m, const ['whatsapp', 'whatsapp_tel', 'whatsapp_phone']);
    final wa = Misafirhane.parseTurkishMobileE164(rawWa) != null
        ? rawWa.trim()
        : '';
    if (url.isEmpty && mail.isEmpty && mail2.isEmpty && wa.isEmpty) return null;
    return FacilityReservationEntry(
      il: il,
      isim: isim,
      rezervasyonUrl: url,
      eposta: mail,
      eposta2: mail2,
      whatsapp: wa,
    );
  }

  static String _sanitizeHttpUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return '';
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return '';
    if (uri.host.isEmpty) return '';
    return trimmed;
  }

  static String _sanitizeEmail(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    final re = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    return re.hasMatch(trimmed) ? trimmed : '';
  }

  static String _str(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null) {
        final s = v.toString().trim();
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  static void _log(String message, [StackTrace? st]) {
    debugPrint('[FacilityReservationRepository] $message');
    if (kDebugMode && st != null) debugPrint(st.toString());
  }
}
