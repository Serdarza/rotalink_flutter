import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../billing/premium_auth_service.dart';
import '../models/misafirhane.dart';
import 'reservation_message_builder.dart';

/// Kullanıcı rezervasyon asistanına girdiğinde veya başvuru gönderdiğinde
/// `admin.rotalink.tr` paneline gizlilik dostu, engellemesiz telemetri yollar.
abstract final class ReservationTelemetryService {
  static final Uri _endpoint = Uri.https(
    'admin.rotalink.tr',
    '/public/reservation-requests',
  );
  static final DateFormat _isoDay = DateFormat('yyyy-MM-dd');

  /// Testlerde ağ isteğini yakalamak için kullanılır.
  @visibleForTesting
  static Future<void> Function(Uri uri, Map<String, Object?> payload)?
  transportOverride;

  static Future<void> logEvent({
    required Misafirhane facility,
    required String action,
    required String channel,
    ReservationRequestDraft? draft,
    String targetContact = '',
  }) async {
    try {
      String userRef = 'Misafir';
      try {
        final user = PremiumAuthService.instance.currentUser;
        if (user != null) {
          final email = user.email?.trim() ?? '';
          if (email.isNotEmpty) {
            userRef = email;
          } else if (user.uid.trim().isNotEmpty) {
            userRef = user.isAnonymous ? 'Misafir (${user.uid.substring(0, user.uid.length.clamp(0, 6))})' : user.uid;
          }
        }
      } catch (_) {
        userRef = 'Misafir';
      }

      final platform = switch (defaultTargetPlatform) {
        TargetPlatform.iOS || TargetPlatform.macOS => 'ios',
        TargetPlatform.android => 'android',
        _ => 'other',
      };

      final payload = <String, Object?>{
        'facilityId': facility.stableFacilityId,
        'il': facility.il,
        'isim': facility.isim,
        'action': action,
        'channel': channel,
        'applicantStatus': draft?.profile.statu.name ?? '',
        'checkIn': draft == null ? '' : _isoDay.format(draft.checkIn),
        'checkOut': draft == null ? '' : _isoDay.format(draft.checkOut),
        'nights': draft?.nights ?? 0,
        'adults': draft?.adults ?? 0,
        'children': draft?.children ?? 0,
        'targetContact': targetContact,
        'userRef': userRef,
        'platform': platform,
      };

      final override = transportOverride;
      if (override != null) {
        await override(_endpoint, payload);
        return;
      }

      final client = http.Client();
      try {
        await client
            .post(
              _endpoint,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 4));
      } finally {
        client.close();
      }
    } catch (_) {
      // Kullanıcı deneyimini asla kesintiye uğratmaz.
    }
  }
}
