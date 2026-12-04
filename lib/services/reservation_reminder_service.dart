import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/misafirhane.dart';

/// Telefonla rezervasyon alan tesisler için giriş tarihinden 15 gün önce
/// (09:00 İstanbul saati) yerel arama hatırlatıcısı kurar.
abstract final class ReservationReminderService {
  static const _channelId = 'rotalink_reservation_reminders';
  static const _channelName = 'Rezervasyon hatırlatıcıları';
  static const _channelDescription =
      'Konaklama tarihinden önce tesisi aramak için yerel hatırlatma';
  static const _idBase = 960_000;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _tzReady = false;

  static void _ensureTimezone() {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    _tzReady = true;
  }

  /// Hatırlatma tarihini hesaplar: girişten [daysBefore] gün önce saat 09:00.
  /// Bu tarih geçmişte kalıyorsa en erken uygun zamanı (yarın 09:00 veya 1 saat sonra) döner.
  static DateTime computeReminderDate(
    DateTime checkIn, {
    int daysBefore = 15,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final candidate = DateTime(
      checkIn.year,
      checkIn.month,
      checkIn.day,
      9,
      0,
    ).subtract(Duration(days: daysBefore));
    if (candidate.isAfter(current.add(const Duration(minutes: 5)))) {
      return candidate;
    }
    final tomorrowMorning = DateTime(
      current.year,
      current.month,
      current.day,
      9,
      0,
    ).add(const Duration(days: 1));
    if (tomorrowMorning.isBefore(checkIn)) {
      return tomorrowMorning;
    }
    return current.add(const Duration(hours: 1));
  }

  /// Hatırlatıcıyı planlar; [scheduledAt] verilmişse o tarih/saate, verilmemişse
  /// girişten [daysBefore] gün önce 09:00'a kurar. Başarılıysa planlanan [DateTime] döner.
  static Future<DateTime?> scheduleCallReminder({
    required Misafirhane facility,
    required DateTime checkIn,
    DateTime? scheduledAt,
    int daysBefore = 15,
  }) async {
    if (kIsWeb) return null;
    try {
      _ensureTimezone();
      final scheduled =
          scheduledAt ?? computeReminderDate(checkIn, daysBefore: daysBefore);
      final tzDate = tz.TZDateTime.from(scheduled, tz.local);
      final id =
          _idBase + (facility.stableFacilityId.hashCode.abs() % 30_000);
      final title = 'Rezervasyon araması: ${facility.isim.trim()}';
      final phone = facility.telefonNumaralari.isNotEmpty
          ? ' (${facility.telefonNumaralari.first})'
          : '';
      final body =
          '${checkIn.day.toString().padLeft(2, '0')}.${checkIn.month.toString().padLeft(2, '0')}.${checkIn.year} '
          'konaklamanız için tesisi arayıp yer durumunu teyit etmeyi unutmayın$phone.';

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tzDate,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      return scheduled;
    } catch (e) {
      debugPrint('[ReservationReminderService] planlanamadı: $e');
      return null;
    }
  }
}
