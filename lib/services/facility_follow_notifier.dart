import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, kIsWeb, visibleForTesting;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/github_camp_config.dart';
import '../data/facility_follow_store.dart';
import '../data/facility_price_repository.dart';
import '../data/facility_reservation_repository.dart';
import '../data/github_fiyat_data_source.dart';
import '../data/github_rezervasyon_data_source.dart';
import '../data/kamp_repository.dart';
import '../models/facility_price_entry.dart';
import '../utils/text_encoding.dart';
import 'holiday_notification_scheduler.dart';
import 'network_service.dart';

class FollowDiffOutcome {
  const FollowDiffOutcome({
    required this.nextMap,
    required this.notifiedChanges,
    required this.storeChanged,
  });

  final Map<String, FollowedItem> nextMap;
  final List<FollowedItem> notifiedChanges;
  final bool storeChanged;
}

/// Takip edilen tesis ve kamplarda fiyat, rezervasyon veya bilgi
/// değişikliklerini yerel olarak karşılaştırır ve bildirim üretir.
class FacilityFollowNotifier {
  FacilityFollowNotifier._();

  static final FacilityFollowNotifier instance = FacilityFollowNotifier._();

  static const channelId = 'rotalink_followed_updates';
  static const channelName = 'Takip edilen tesis ve kamplar';
  static const channelDescription =
      'Takip ettiğiniz tesis ve kamplarda fiyat veya rezervasyon güncellemesi olduğunda bildirim';
  static const notificationId = 970_001;
  static const notificationPayload = 'open_followed_updates';
  static const _pendingOpenKey = 'rotalink_pending_open_followed_v1';
  static const _userAgent = 'RotalinkFlutter/1.0 (https://rotalink.tr)';

  /// Kullanıcı bildirime dokundukça artar; ana iskelet dinler.
  static final ValueNotifier<int> openRequests = ValueNotifier<int>(0);
  static bool _pendingOpen = false;

  bool _started = false;
  Future<void>? _checkInFlight;

  static void requestOpen() {
    _pendingOpen = true;
    openRequests.value++;
  }

  static bool get hasPendingOpen => _pendingOpen;

  static bool consumePendingOpen() {
    final had = _pendingOpen;
    _pendingOpen = false;
    return had;
  }

  static Future<void> markPendingOpenInPrefs({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(_pendingOpenKey, true);
  }

  static Future<bool> consumePendingOpenInPrefs({
    SharedPreferences? prefs,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.reload();
    final had = p.getBool(_pendingOpenKey) ?? false;
    if (had) {
      await p.remove(_pendingOpenKey);
    }
    return had;
  }

  static Future<void> requestNotificationPermissionSafely() async {
    if (kIsWeb) return;
    try {
      await HolidayNotificationScheduler.requestPermissions();
    } catch (_) {
      // Widget testleri veya platform izin eklentisi olmayan ortamlarda sessizce geç.
    }
  }

  void start() {
    if (_started) return;
    _started = true;
    FacilityPriceRepository.instance.updates.addListener(_onRepositoryChanged);
    FacilityReservationRepository.instance.revision.addListener(
      _onRepositoryChanged,
    );
    KampRepository.instance.items.addListener(_onRepositoryChanged);
  }

  @visibleForTesting
  void stopForTest() {
    if (!_started) return;
    _started = false;
    FacilityPriceRepository.instance.updates.removeListener(
      _onRepositoryChanged,
    );
    FacilityReservationRepository.instance.revision.removeListener(
      _onRepositoryChanged,
    );
    KampRepository.instance.items.removeListener(_onRepositoryChanged);
    _pendingOpen = false;
    openRequests.value = 0;
  }

  void _onRepositoryChanged() {
    unawaited(checkNow());
  }

  Future<List<FollowedItem>> checkNow({
    bool allowNotify = true,
    SharedPreferences? prefs,
    Future<void> Function(String title, String body)? onNotifyForTest,
  }) {
    final inFlight = _checkInFlight;
    if (inFlight != null && prefs == null && onNotifyForTest == null) {
      return inFlight.then((_) => const <FollowedItem>[]);
    }
    final completer = Completer<List<FollowedItem>>();
    _checkInFlight = completer.future;
    () async {
      try {
        await FacilityFollowStore.instance.ensureLoaded(prefs: prefs);
        final current = FacilityFollowStore.instance.items.value;
        if (current.isEmpty) {
          completer.complete(const <FollowedItem>[]);
          return;
        }

        final priceRepo = FacilityPriceRepository.instance;
        final rezRepo = FacilityReservationRepository.instance;
        final camps = KampRepository.instance.items.value;

        final campsById = camps.isEmpty
            ? null
            : <String, KampAlani>{
                for (final c in camps) FacilityFollowStore.campId(c): c,
              };

        final outcome = evaluateDiffs(
          current: current,
          lookupPrice: priceRepo.isReady ? priceRepo.lookup : null,
          lookupReservation: rezRepo.count > 0 ? rezRepo.lookup : null,
          campsById: campsById,
          nowMs: DateTime.now().millisecondsSinceEpoch,
        );

        if (outcome.storeChanged) {
          await FacilityFollowStore.instance.applyUpdates(
            outcome.nextMap,
            prefs: prefs,
          );
        }

        if (outcome.notifiedChanges.isNotEmpty && allowNotify) {
          final msg = buildNotificationMessage(outcome.notifiedChanges);
          if (onNotifyForTest != null) {
            await onNotifyForTest(msg.title, msg.body);
          } else {
            await _showForegroundNotification(msg.title, msg.body);
          }
        }
        completer.complete(outcome.notifiedChanges);
      } catch (e, st) {
        debugPrint('[FacilityFollowNotifier] kontrol hatası: $e\n$st');
        if (!completer.isCompleted) {
          completer.complete(const <FollowedItem>[]);
        }
      } finally {
        _checkInFlight = null;
      }
    }();
    return completer.future;
  }

  /// Arka plan Worker görevi: takip listesi boşsa ağ isteği atmaz.
  static Future<void> runBackgroundCheck() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final current = FacilityFollowStore.decodeFromPrefs(prefs);
    if (current.isEmpty) return;
    if (!await NetworkService.instance.isConnected()) return;

    final hasFacilities = current.values.any(
      (e) => e.kind == FollowedKind.facility,
    );
    final hasCamps = current.values.any((e) => e.kind == FollowedKind.camp);

    if (hasFacilities) {
      final priceJson = await GithubFiyatDataSource.fetchFiyatlarFromGitHub();
      if (priceJson != null) {
        FacilityPriceRepository.instance.applyJsonString(priceJson);
      }
      final rezJson = await GithubRezervasyonDataSource.fetchFromGitHub();
      if (rezJson != null) {
        FacilityReservationRepository.instance.applyJsonString(rezJson);
      }
    }

    if (hasCamps) {
      try {
        final res = await http
            .get(GithubCampConfig.uri, headers: const {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 30));
        if (res.statusCode == 200) {
          final body = responseText(res).trim();
          if (body.isNotEmpty) {
            KampRepository.instance.applyJsonString(body);
          }
        }
      } catch (e) {
        debugPrint('[FacilityFollowNotifier] kamp arka plan hatası: $e');
      }
    }

    final priceRepo = FacilityPriceRepository.instance;
    final rezRepo = FacilityReservationRepository.instance;
    final camps = KampRepository.instance.items.value;
    final campsById = camps.isEmpty
        ? null
        : <String, KampAlani>{
            for (final c in camps) FacilityFollowStore.campId(c): c,
          };

    final outcome = evaluateDiffs(
      current: current,
      lookupPrice: priceRepo.isReady ? priceRepo.lookup : null,
      lookupReservation: rezRepo.count > 0 ? rezRepo.lookup : null,
      campsById: campsById,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );

    if (outcome.storeChanged) {
      await FacilityFollowStore.writeToPrefs(prefs, outcome.nextMap);
    }

    if (outcome.notifiedChanges.isEmpty) return;
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;

    final msg = buildNotificationMessage(outcome.notifiedChanges);
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_rotalink'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await _showWithPlugin(plugin, msg.title, msg.body);
  }

  @visibleForTesting
  static FollowDiffOutcome evaluateDiffs({
    required Map<String, FollowedItem> current,
    required FacilityPriceEntry? Function(String il, String isim)? lookupPrice,
    required FacilityReservationEntry? Function(String il, String isim)?
    lookupReservation,
    required Map<String, KampAlani>? campsById,
    required int nowMs,
  }) {
    if (current.isEmpty) {
      return FollowDiffOutcome(
        nextMap: current,
        notifiedChanges: const [],
        storeChanged: false,
      );
    }

    final nextMap = Map<String, FollowedItem>.from(current);
    final notifiedChanges = <FollowedItem>[];
    var storeChanged = false;

    for (final entry in current.entries) {
      var item = entry.value;
      final summaries = <String>[];
      var itemModified = false;

      if (item.kind == FollowedKind.facility) {
        if (lookupPrice != null) {
          final priceEntry = lookupPrice(item.il, item.isim);
          final nextPriceSig = FacilityFollowStore.facilityPriceSignature(
            priceEntry,
          );
          final prevPriceSig = item.priceSignature;
          if (prevPriceSig == null) {
            item = item.copyWith(priceSignature: nextPriceSig);
            itemModified = true;
          } else if (nextPriceSig.isNotEmpty && nextPriceSig != prevPriceSig) {
            summaries.add(
              prevPriceSig.isEmpty
                  ? 'Güncel fiyat bilgisi eklendi'
                  : 'Fiyat tarifesi güncellendi',
            );
            item = item.copyWith(priceSignature: nextPriceSig);
            itemModified = true;
          }
        }

        if (lookupReservation != null) {
          final rezEntry = lookupReservation(item.il, item.isim);
          final nextRezSig = rezEntry == null
              ? ''
              : FacilityFollowStore.facilityReservationSignature(
                  rezervasyonUrl: rezEntry.rezervasyonUrl,
                  eposta: rezEntry.eposta,
                  eposta2: rezEntry.eposta2,
                  whatsapp: rezEntry.whatsapp,
                );
          final prevRezSig = item.reservationSignature;
          if (prevRezSig == null) {
            item = item.copyWith(reservationSignature: nextRezSig);
            itemModified = true;
          } else if (nextRezSig.isNotEmpty && nextRezSig != prevRezSig) {
            summaries.add(_describeReservationDiff(prevRezSig, nextRezSig));
            item = item.copyWith(reservationSignature: nextRezSig);
            itemModified = true;
          }
        }
      } else if (item.kind == FollowedKind.camp && campsById != null) {
        final camp = campsById[item.id];
        if (camp != null) {
          final nextCampSig = FacilityFollowStore.campSnapshotSignature(camp);
          final prevCampSig = item.campSignature;
          if (prevCampSig == null) {
            item = item.copyWith(campSignature: nextCampSig);
            itemModified = true;
          } else if (nextCampSig != prevCampSig) {
            summaries.add(_describeCampDiff(prevCampSig, nextCampSig));
            item = item.copyWith(campSignature: nextCampSig);
            itemModified = true;
          }
        }
      }

      if (summaries.isNotEmpty) {
        final combinedSummary = summaries.join(' · ');
        item = item.copyWith(
          lastUpdateSummary: combinedSummary,
          lastUpdatedAtMs: nowMs,
          hasUnreadUpdate: true,
        );
        notifiedChanges.add(item);
        itemModified = true;
      }

      if (itemModified) {
        nextMap[entry.key] = item;
        storeChanged = true;
      }
    }

    return FollowDiffOutcome(
      nextMap: Map<String, FollowedItem>.unmodifiable(nextMap),
      notifiedChanges: notifiedChanges,
      storeChanged: storeChanged,
    );
  }

  static String _describeReservationDiff(String before, String after) {
    final prev = before.split('|');
    final next = after.split('|');
    String at(List<String> list, int idx) => idx < list.length ? list[idx] : '';
    final prevUrl = at(prev, 0);
    final nextUrl = at(next, 0);
    final prevMail = at(prev, 1);
    final nextMail = at(next, 1);
    final prevWa = at(prev, 3);
    final nextWa = at(next, 3);

    if (prevUrl.isEmpty && nextUrl.isNotEmpty) {
      return 'Online rezervasyon eklendi';
    }
    if ((prevMail.isEmpty && nextMail.isNotEmpty) ||
        (prevWa.isEmpty && nextWa.isNotEmpty)) {
      return 'E-posta / WhatsApp başvuru bilgisi eklendi';
    }
    return 'Rezervasyon bilgisi güncellendi';
  }

  static String _describeCampDiff(String before, String after) {
    final prev = before.split('|');
    final next = after.split('|');
    String at(List<String> list, int idx) => idx < list.length ? list[idx] : '';
    final feeChanged =
        at(prev, 0) != at(next, 0) ||
        at(prev, 1) != at(next, 1) ||
        at(prev, 2) != at(next, 2);
    if (feeChanged) return 'Kamp ücreti güncellendi';

    final contactChanged =
        at(prev, 3) != at(next, 3) ||
        at(prev, 4) != at(next, 4) ||
        at(prev, 5) != at(next, 5);
    if (contactChanged) return 'Kamp iletişim/rezervasyon bilgisi güncellendi';

    return 'Kamp bilgileri güncellendi';
  }

  @visibleForTesting
  static ({String title, String body}) buildNotificationMessage(
    List<FollowedItem> changed,
  ) {
    if (changed.length == 1) {
      final item = changed.single;
      return (
        title: '${item.isim} güncellendi',
        body: item.lastUpdateSummary ?? 'Yeni güncelleme var.',
      );
    }
    return (
      title: '${changed.length} takip ettiğiniz yer güncellendi',
      body: changed
          .take(4)
          .map((e) => '• ${e.isim}: ${e.lastUpdateSummary ?? 'Güncellendi'}')
          .join('\n'),
    );
  }

  static Future<void> _showForegroundNotification(
    String title,
    String body,
  ) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await HolidayNotificationScheduler.initialize();
      final plugin = FlutterLocalNotificationsPlugin();
      await _showWithPlugin(plugin, title, body);
    } catch (e) {
      debugPrint('[FacilityFollowNotifier] yerel bildirim gösterilemedi: $e');
    }
  }

  static Future<void> _showWithPlugin(
    FlutterLocalNotificationsPlugin plugin,
    String title,
    String body,
  ) {
    return plugin.show(
      notificationId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(
            body,
            summaryText: 'Rotalink Takip',
          ),
          icon: 'ic_stat_rotalink',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: notificationPayload,
    );
  }
}
