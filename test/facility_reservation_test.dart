import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rotalink_flutter/billing/free_reservation_quota.dart';
import 'package:rotalink_flutter/billing/premium_presentation.dart';
import 'package:rotalink_flutter/data/applicant_profile_store.dart';
import 'package:rotalink_flutter/data/facility_reservation_repository.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/services/reservation_message_builder.dart';
import 'package:rotalink_flutter/services/reservation_reminder_service.dart';
import 'package:rotalink_flutter/services/reservation_telemetry_service.dart';
import 'package:rotalink_flutter/widgets/facility_reservation_card.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FreeReservationQuota.instance.resetForTest(serverLimit: 1);
  });

  tearDown(() {
    FacilityReservationRepository.instance.clearForTest();
    ReservationTelemetryService.transportOverride = null;
  });

  group('FacilityReservationRepository', () {
    test('il + isim ile online URL ve e-posta eslestirir', () {
      FacilityReservationRepository.instance.loadFromRawJsonForTest('''
      [
        {
          "il": "Ankara",
          "isim": "Başkent Öğretmenevi",
          "rezervasyonUrl": "https://baskentogretmenevi.com.tr/rezervasyon",
          "eposta": "info@baskentogretmenevi.com.tr"
        },
        {
          "il": "İzmir",
          "isim": "Hatalı Link Testi",
          "rezervasyonUrl": "javascript:alert(1)",
          "eposta": "gecersiz-mail"
        }
      ]
      ''');

      expect(FacilityReservationRepository.instance.count, 1);
      const base = Misafirhane(
        isim: 'Başkent Öğretmenevi',
        il: 'Ankara',
        adres: 'Beşevler',
        telefon: '0312 212 96 40',
        latitude: 39.93,
        longitude: 32.82,
        tip: 'Öğretmenevi',
      );
      final resolved = FacilityReservationRepository.instance.resolveFacility(
        base,
      );
      expect(resolved.hasOnlineReservation, isTrue);
      expect(resolved.hasContactEmail, isTrue);
      expect(
        resolved.rezervasyonUrl,
        'https://baskentogretmenevi.com.tr/rezervasyon',
      );
      expect(resolved.eposta, 'info@baskentogretmenevi.com.tr');
    });

    test('eposta2 destegi ile iki e-postayi tekillestirir ve mailto üretir', () {
      FacilityReservationRepository.instance.loadFromRawJsonForTest('''
      [
        {
          "il": "İstanbul",
          "isim": "İstanbul Beyoğlu Öğretmen Evi",
          "rezervasyonUrl": "",
          "eposta": "345140@meb.k12.tr",
          "eposta2": "resepsiyon@beyogluogretmenevi.gov.tr"
        },
        {
          "il": "Ankara",
          "isim": "Tekil Mail Testi",
          "rezervasyonUrl": "",
          "eposta": "aynisi@ornek.gov.tr",
          "eposta2": "AYNISI@ORNEK.GOV.TR"
        }
      ]
      ''');

      final dual = FacilityReservationRepository.instance.resolveFacility(
        const Misafirhane(
          isim: 'İstanbul Beyoğlu Öğretmen Evi',
          il: 'İstanbul',
          adres: 'Beyoğlu',
          telefon: '0212 252 43 43',
          latitude: 41.0,
          longitude: 28.9,
          tip: 'Öğretmenevi',
        ),
      );
      expect(dual.contactEmails, [
        '345140@meb.k12.tr',
        'resepsiyon@beyogluogretmenevi.gov.tr',
      ]);
      final draft = ReservationRequestDraft(
        checkIn: DateTime(2026, 7, 10),
        checkOut: DateTime(2026, 7, 12),
        adults: 2,
        profile: const ApplicantProfile(
          adSoyad: 'Ayşe Demir',
          statu: ApplicantStatus.kurumPersoneli,
        ),
      );
      final uri = ReservationMessageBuilder.buildMailtoUri(dual, draft);
      expect(
        uri.path,
        '345140@meb.k12.tr,resepsiyon@beyogluogretmenevi.gov.tr',
      );

      final single = FacilityReservationRepository.instance.resolveFacility(
        const Misafirhane(
          isim: 'Tekil Mail Testi',
          il: 'Ankara',
          adres: 'Çankaya',
          telefon: '0312 000 00 00',
          latitude: 39.9,
          longitude: 32.8,
          tip: 'Misafirhane',
        ),
      );
      expect(single.contactEmails, ['aynisi@ornek.gov.tr']);
    });

    test('whatsapp overlay alani iki sabit hat varken bile cep numarasini cozer', () {
      FacilityReservationRepository.instance.loadFromRawJsonForTest('''
      [
        {
          "il": "Adıyaman",
          "isim": "Adıyaman Öğretmenevi",
          "rezervasyonUrl": "",
          "eposta": "",
          "whatsapp": "0545 827 71 02"
        },
        {
          "il": "Ankara",
          "isim": "Sabit Hat Red Testi",
          "rezervasyonUrl": "",
          "eposta": "",
          "whatsapp": "0312 111 22 33"
        }
      ]
      ''');

      expect(FacilityReservationRepository.instance.count, 1);
      const base = Misafirhane(
        isim: 'Adıyaman Öğretmenevi',
        il: 'Adıyaman',
        adres: 'Merkez',
        telefon: '(0416) 2022468',
        telefon2: '0416 214 24 11',
        latitude: 37.76,
        longitude: 38.27,
        tip: 'Öğretmenevi',
      );
      final resolved = FacilityReservationRepository.instance.resolveFacility(
        base,
      );
      expect(resolved.whatsapp, '0545 827 71 02');
      expect(resolved.whatsAppPhoneE164, '905458277102');
      expect(resolved.hasWhatsAppReservation, isTrue);
      expect(resolved.telefon2, '0416 214 24 11');
      expect(FacilityReservationRepository.instance.hasReservationFor(base), isTrue);
    });
  });

  group('ReservationMessageBuilder & Reminder', () {
    const facility = Misafirhane(
      isim: 'Antalya Polisevi',
      il: 'Antalya',
      adres: 'Muratpaşa',
      telefon: '0242 243 00 00',
      latitude: 36.88,
      longitude: 30.70,
      tip: 'Polisevi',
      fiyatKamuPersoneli: '1.200 TL',
      eposta: 'rezervasyon@antalyapolisevi.gov.tr',
    );

    test('resmi e-posta ve mailto URI uretir', () {
      final draft = ReservationRequestDraft(
        checkIn: DateTime(2026, 7, 10),
        checkOut: DateTime(2026, 7, 13),
        adults: 2,
        children: 1,
        profile: const ApplicantProfile(
          adSoyad: 'Ahmet Yılmaz',
          statu: ApplicantStatus.kamuPersoneli,
          kurumAdi: 'MEB',
          telefon: '0532 000 00 00',
        ),
      );
      final uri = ReservationMessageBuilder.buildMailtoUri(facility, draft);
      expect(uri.scheme, 'mailto');
      expect(uri.path, 'rezervasyon@antalyapolisevi.gov.tr');
      final body = ReservationMessageBuilder.buildEmailBody(facility, draft);
      expect(body, contains('Antalya Polisevi Müdürlüğüne'));
      expect(body, contains('10.07.2026 giriş, 13.07.2026 çıkış (3 gece)'));
      expect(body, contains('2 yetişkin, 1 çocuk'));
      expect(body, contains('Ahmet Yılmaz'));
    });

    test('arama hatirlaticisi giristen 15 gun once 09:00 hesaplar', () {
      final now = DateTime(2026, 6, 1, 10, 0);
      final checkIn = DateTime(2026, 7, 20);
      final reminder = ReservationReminderService.computeReminderDate(
        checkIn,
        daysBefore: 15,
        now: now,
      );
      expect(reminder, DateTime(2026, 7, 5, 9, 0));
    });
  });

  group('FacilityReservationCard widget', () {
    Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('online rezervasyon rozetini gosterir', (tester) async {
      const f = Misafirhane(
        isim: 'Başkent Öğretmenevi',
        il: 'Ankara',
        adres: 'Beşevler',
        telefon: '0312 212 96 40',
        latitude: 39.93,
        longitude: 32.82,
        tip: 'Öğretmenevi',
        rezervasyonUrl: 'https://baskentogretmenevi.com.tr/rezervasyon',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: f,
            onCall: () {},
            overrideUnlocked: false,
          ),
        ),
      );
      expect(find.text('Online Rezervasyon Mevcut'), findsOneWidget);
      expect(find.text('Ücretsiz Dene (1 / 1)'), findsOneWidget);

      FreeReservationQuota.instance.applyServerLimit(0);
      await tester.pump();
      expect(find.text('Hakkınız Bitti, Pro ile Devam Edin'), findsOneWidget);
    });

    test('Gumus paketi admin fiyat hakkini ceker ve donemde duser', () async {
      final silverAccount = PremiumAccountSnapshot(
        plan: PremiumPlan.silver,
        status: PremiumSubscriptionStatus.active,
        periodEndsAt: DateTime.utc(2026, 8, 1),
        priceUsage: const PremiumQuotaSnapshot(total: 7, used: 2, remaining: 5),
      );
      final before = FreeReservationQuota.instance.snapshotFor(silverAccount);
      expect(before.total, 7);
      expect(before.remaining, 7);

      final ok = await FreeReservationQuota.instance.unlockForAccount(
        silverAccount,
        'Ankara\u0001Başkent Öğretmenevi',
      );
      expect(ok, isTrue);
      final after = FreeReservationQuota.instance.snapshotFor(silverAccount);
      expect(after.used, 1);
      expect(after.remaining, 6);

      // Ayni tesis tekrar hak dusmez.
      await FreeReservationQuota.instance.unlockForAccount(
        silverAccount,
        'Ankara\u0001Başkent Öğretmenevi',
      );
      expect(FreeReservationQuota.instance.snapshotFor(silverAccount).remaining, 6);
    });

    testWidgets('sadece e-posta varsa hazir e-posta rozetini gosterir', (
      tester,
    ) async {
      const f = Misafirhane(
        isim: 'Örnek Misafirhane',
        il: 'Bursa',
        adres: 'Osmangazi',
        telefon: '0224 000 00 00',
        latitude: 40.18,
        longitude: 29.06,
        tip: 'Öğretmenevi',
        eposta: 'iletisim@ornek.gov.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: f,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(find.text('Hazır E-posta ile Talep İlet'), findsOneWidget);
      expect(find.text('E-Posta İle Başvuru Talebi Oluştur'), findsOneWidget);
    });

    testWidgets('ikisi de yoksa rezervasyon karti gizlenir', (
      tester,
    ) async {
      const f = Misafirhane(
        isim: 'Sadece Telefon Tesisi',
        il: 'Konya',
        adres: 'Meram',
        telefon: '0332 000 00 00',
        latitude: 37.87,
        longitude: 32.48,
        tip: 'DSİ Misafirhanesi',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: f,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(find.text('Rezervasyon Talep Asistanı'), findsNothing);
      expect(find.byKey(const ValueKey('facility-reservation-cta')), findsNothing);
    });

    test('cep numarasi normalizasyonu ve WhatsApp URI uretimi calisir', () {
      expect(Misafirhane.parseTurkishMobileE164('0 (530) 637 88 68'), '905306378868');
      expect(Misafirhane.parseTurkishMobileE164('+90 505 318 17 02'), '905053181702');
      expect(Misafirhane.parseTurkishMobileE164('(0266) 324 60 09 / 0505 318 10 40'), '905053181040');
      expect(Misafirhane.parseTurkishMobileE164('(0324) 328 81 11 / (0554) 959 57 06'), '905549595706');
      expect(Misafirhane.parseTurkishMobileE164('0312 212 96 40'), isNull);

      const mobileFacility = Misafirhane(
        isim: 'Uluırmak Uygulama Oteli',
        il: 'Aksaray',
        adres: 'Merkez',
        telefon: '05306378868',
        latitude: 38.37,
        longitude: 34.03,
        tip: 'Uygulama Oteli',
      );
      expect(mobileFacility.hasWhatsAppReservation, isTrue);
      expect(mobileFacility.displayMobilePhone, '0530 637 88 68');
      expect(
        FacilityReservationRepository.instance.hasReservationFor(mobileFacility),
        isTrue,
      );

      final draft = ReservationRequestDraft(
        checkIn: DateTime(2026, 7, 10),
        checkOut: DateTime(2026, 7, 12),
        adults: 2,
        profile: const ApplicantProfile(
          adSoyad: 'Mehmet Kaya',
          statu: ApplicantStatus.kamuPersoneli,
        ),
      );
      final waUri = ReservationMessageBuilder.buildWhatsAppUri(mobileFacility, draft);
      expect(waUri.host, 'wa.me');
      expect(waUri.path, '/905306378868');
      final decodedWa = Uri.decodeFull(waUri.query);
      expect(decodedWa, contains('Uluırmak Uygulama Oteli Müdürlüğüne'));
      expect(decodedWa, contains('Başvuru Bilgileri:'));
      expect(decodedWa, contains('\n'));
    });

    testWidgets('online yoksa ve cep numarasi varsa WhatsApp karti ve akisi gosterilir', (
      tester,
    ) async {
      const mobileOnly = Misafirhane(
        isim: 'Sincik Öğretmenevi',
        il: 'Adıyaman',
        adres: 'Sincik',
        telefon: '(0541) 9510369',
        latitude: 38.03,
        longitude: 38.61,
        tip: 'Öğretmenevi',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: mobileOnly,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(find.text('WhatsApp ile Talep İlet'), findsOneWidget);
      expect(find.text('WhatsApp İle Başvuru Talebi Oluştur'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('facility-reservation-cta')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reservation-send-whatsapp-btn')), findsOneWidget);
      expect(find.text('WhatsApp Alıcı: 0541 951 03 69'), findsOneWidget);
    });

    testWidgets('hem e-posta hem cep varsa ikisini de acar', (
      tester,
    ) async {
      const both = Misafirhane(
        isim: 'Aydın Polisevi',
        il: 'Aydın',
        adres: 'Efeler',
        telefon: '0 505 318 09 40',
        latitude: 37.84,
        longitude: 27.84,
        tip: 'Polisevi',
        eposta: 'aydinpolisevi@egm.gov.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: both,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(find.text('Hazır E-posta / WhatsApp ile Talep İlet'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('facility-reservation-cta')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reservation-send-email-btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('reservation-send-whatsapp-btn')), findsOneWidget);
    });

    testWidgets('sivil kalamayan tesiste uyari verir ve sivil seciliyken gondermeyi engeller', (
      tester,
    ) async {
      const artvinPolis = Misafirhane(
        isim: 'Artvin Polisevi',
        il: 'Artvin',
        adres: 'Merkez',
        telefon: '0466 212 00 00',
        latitude: 41.18,
        longitude: 41.82,
        tip: 'Polisevi',
        eposta: 'artvin@egm.gov.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: artvinPolis,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(
        find.text('Yalnızca kamu / kurum personeli · Sivil konaklayamaz'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('facility-reservation-cta')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sivil'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reservation-eligibility-blocked')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('reservation-send-email-btn')),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.text('Kamu'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reservation-eligibility-blocked')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('reservation-eligibility-allowed')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('reservation-send-email-btn')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('sartli polisevinde uyari gosterir, konaklamasiz tesiste kart gizlenir', (
      tester,
    ) async {
      const aydinPolis = Misafirhane(
        isim: 'Aydın Polisevi',
        il: 'Aydın',
        adres: 'Efeler',
        telefon: '0256 212 00 00',
        latitude: 37.84,
        longitude: 27.84,
        tip: 'Polisevi',
        eposta: 'aydin@egm.gov.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: aydinPolis,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(
        find.text('Sivil konaklama şarta bağlıdır'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('facility-reservation-cta')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sivil'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reservation-eligibility-conditional')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('reservation-send-email-btn')),
            )
            .onPressed,
        isNotNull,
      );

      const giresunPolis = Misafirhane(
        isim: 'Giresun Polisevi',
        il: 'Giresun',
        adres: 'Merkez',
        telefon: '0505 318 28 21',
        latitude: 40.91,
        longitude: 38.39,
        tip: 'Polisevi',
        eposta: 'giresun@egm.gov.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: giresunPolis,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('facility-reservation-cta')), findsNothing);
    });

    testWidgets('rezervasyon acilisi ve gonderim telemetrisi loglanir', (
      tester,
    ) async {
      final events = <Map<String, Object?>>[];
      ReservationTelemetryService.transportOverride = (_, payload) async {
        events.add(payload);
      };
      const ankaraOgretmen = Misafirhane(
        isim: 'Başkent Öğretmenevi',
        il: 'Ankara',
        adres: 'Beşevler',
        telefon: '0532 123 45 67',
        latitude: 39.93,
        longitude: 32.83,
        tip: 'Öğretmenevi',
        eposta: 'baskent@meb.k12.tr',
      );
      await tester.pumpWidget(
        wrap(
          FacilityReservationCard(
            facility: ankaraOgretmen,
            onCall: () {},
            overrideUnlocked: true,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('facility-reservation-cta')));
      await tester.pumpAndSettle();

      expect(events, hasLength(1));
      expect(events.first['action'], 'open');
      expect(events.first['il'], 'Ankara');
      expect(events.first['isim'], 'Başkent Öğretmenevi');

      final emailBtn = find.byKey(const ValueKey('reservation-send-email-btn'));
      await tester.ensureVisible(emailBtn);
      await tester.pumpAndSettle();
      await tester.tap(emailBtn);
      await tester.pumpAndSettle();

      final waBtn = find.byKey(
        const ValueKey('reservation-send-whatsapp-btn'),
      );
      await tester.ensureVisible(waBtn);
      await tester.pumpAndSettle();
      await tester.tap(waBtn);
      await tester.pumpAndSettle();

      expect(events.map((e) => e['action']), ['open', 'email', 'whatsapp']);
    });
  });
}
