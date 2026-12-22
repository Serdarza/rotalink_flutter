import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rotalink_flutter/data/guide_repository.dart';
import 'package:rotalink_flutter/data/partner_deal_repository.dart';
import 'package:rotalink_flutter/models/partner_deal.dart';
import 'package:rotalink_flutter/screens/explore_hub_screen.dart';
import 'package:rotalink_flutter/screens/partner_deal_detail_screen.dart';
import 'package:rotalink_flutter/widgets/partner_apply_sheet.dart';
import 'package:rotalink_flutter/widgets/partner_vitrin_carousel.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _samplePartnersJson = '''
{
  "guncelleme": "2026-12-21",
  "isbirlikleri": [
    {
      "id": "kayseri-erciyes-mountain",
      "isletmeAdi": "Erciyes Mountain Resort & Termal",
      "il": "Kayseri",
      "ilce": "Melikgazi",
      "kategori": "kayak",
      "indirimBaslik": "Rotalink'e Özel %15 İndirim",
      "aciklama": "Konaklamada %15 indirim ve termal SPA girişi.",
      "indirimKodu": "ROTAERC15",
      "sartlar": ["Hafta içi tüm odalarda geçerlidir", "Rezervasyonda Rotalink kodu iletilmelidir"],
      "gorseller": [],
      "vitrinMi": true,
      "listeSabitMi": true,
      "yildizliMi": true,
      "rozetMetni": "Vitrin Yıldızı",
      "oncelik": 1,
      "whatsapp": "0532 111 22 33",
      "telefon": "0352 222 33 44",
      "webUrl": "https://example.com",
      "enlem": 38.54,
      "boylam": 35.53,
      "aktif": true,
      "yayinBaslangic": "2026-12-01",
      "yayinBitis": "2027-03-31",
      "guncellemeTarihi": "2026-12-21"
    },
    {
      "id": "kozakli-termal",
      "isletmeAdi": "Kozaklı Termal Otel & SPA",
      "il": "Nevşehir",
      "ilce": "Kozaklı",
      "kategori": "termal",
      "indirimBaslik": "3. Gece %50 İndirimli",
      "aciklama": "2 gece konaklamaya 3. gece yarı fiyatına.",
      "indirimKodu": "",
      "sartlar": [],
      "gorseller": [],
      "vitrinMi": true,
      "oncelik": 3,
      "whatsapp": "+905559998877",
      "telefon": "",
      "webUrl": "",
      "enlem": null,
      "boylam": null,
      "aktif": true,
      "yayinBaslangic": "2026-12-01",
      "yayinBitis": "2027-03-31",
      "guncellemeTarihi": "2026-12-20"
    },
    {
      "id": "talas-yoresel-konak",
      "isletmeAdi": "Talas Yöresel Konak Restoran",
      "il": "Kayseri",
      "ilce": "Talas",
      "kategori": "restoran",
      "indirimBaslik": "Serpme Kahvaltıda %10 İndirim",
      "aciklama": "Rotalink üyelerine serpme kahvaltıda indirim.",
      "indirimKodu": "TALAS10",
      "sartlar": [],
      "gorseller": [],
      "vitrinMi": false,
      "oncelik": 5,
      "whatsapp": "05321234567",
      "telefon": "",
      "webUrl": "",
      "aktif": true,
      "yayinBaslangic": "2026-12-01",
      "yayinBitis": "2027-03-31",
      "guncellemeTarihi": "2026-12-19"
    },
    {
      "id": "suresi-biten",
      "isletmeAdi": "Eski Kamp Alanı",
      "il": "Bolu",
      "ilce": "Abant",
      "kategori": "kamp",
      "indirimBaslik": "%20 İndirim",
      "aciklama": "Süresi dolmuş kayıt",
      "indirimKodu": "ESKI20",
      "sartlar": [],
      "gorseller": [],
      "vitrinMi": false,
      "oncelik": 1,
      "whatsapp": "",
      "telefon": "",
      "webUrl": "",
      "aktif": true,
      "yayinBaslangic": "2026-01-01",
      "yayinBitis": "2026-06-01",
      "guncellemeTarihi": "2026-05-01"
    }
  ]
}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PartnerDealRepository.instance.clearForTest();
    GuideRepository.instance.clearForTest();
  });

  group('PartnerDeal model & repository', () {
    test('parses, sorts vitrin/priority and filters expired deals', () {
      PartnerDealRepository.instance.loadFromRawJsonForTest(
        _samplePartnersJson,
      );

      final all = PartnerDealRepository.instance.allDeals;
      expect(all.length, 4);
      expect(all.first.id, 'kayseri-erciyes-mountain');
      expect(all.first.listeSabitMi, isTrue);
      expect(all.first.yildizliMi, isTrue);
      expect(all.first.effectiveStarBadge, 'Vitrin Yıldızı');
      expect(all.first.whatsappUri.toString(), startsWith('https://wa.me/905321112233'));

      final activeDec = PartnerDealRepository.instance.activeDeals(
        now: DateTime(2026, 12, 21),
      );
      expect(activeDec.map((d) => d.id), [
        'kayseri-erciyes-mountain',
        'kozakli-termal',
        'talas-yoresel-konak',
      ]);

      final afterExpiry = PartnerDealRepository.instance.activeDeals(
        now: DateTime(2027, 4, 2),
      );
      expect(afterExpiry, isEmpty);
    });

    test('syncs remote JSON with ETag cache and submits partner application', () async {
      final recordedEvents = <String>[];
      final client = MockClient((req) async {
        if (req.url == PartnerDealRepository.remoteJsonUri) {
          if (req.method == 'HEAD') {
            return http.Response('', 200, headers: {'etag': '"v-partners-1"'});
          }
          return http.Response.bytes(
            utf8.encode(_samplePartnersJson),
            200,
            headers: {'etag': '"v-partners-1"'},
          );
        }
        if (req.url == PartnerDealRepository.metricEventPostUri &&
            req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          recordedEvents.add('${body['dealId']}:${body['event']}');
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        if (req.url == PartnerDealRepository.applicationPostUri &&
            req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['businessName'], 'Abant Doğa Otel');
          expect(body['il'], 'Bolu');
          return http.Response(
            jsonEncode({'ok': true, 'id': 'app-123'}),
            201,
          );
        }
        return http.Response('Not found', 404);
      });

      PartnerDealRepository.instance.setHttpClientForTest(client);
      await PartnerDealRepository.instance.refresh();
      expect(PartnerDealRepository.instance.allDeals.length, 4);

      // view oturum içinde tekilleştirilir, whatsapp her tıklamada sayılır
      await PartnerDealRepository.instance.recordConversionEvent(
        'kayseri-erciyes-mountain',
        PartnerConversionEvent.view,
      );
      await PartnerDealRepository.instance.recordConversionEvent(
        'kayseri-erciyes-mountain',
        PartnerConversionEvent.view,
      );
      await PartnerDealRepository.instance.recordConversionEvent(
        'kayseri-erciyes-mountain',
        PartnerConversionEvent.whatsapp,
      );
      expect(recordedEvents, [
        'kayseri-erciyes-mountain:view',
        'kayseri-erciyes-mountain:whatsapp',
      ]);

      final res = await PartnerDealRepository.instance.submitApplication(
        businessName: 'Abant Doğa Otel',
        il: 'Bolu',
        category: PartnerCategory.konaklama,
        offerSummary: '%20 konaklama indirimi',
        phoneWhatsapp: '0532 000 11 22',
      );
      expect(res.ok, isTrue);
      expect(res.id, 'app-123');
    });
  });

  group('Partner widgets & ExploreHubScreen UI', () {
    testWidgets('PartnerVitrinCarousel auto-advances and opens deal on tap', (
      tester,
    ) async {
      PartnerDealRepository.instance.loadFromRawJsonForTest(
        _samplePartnersJson,
      );
      final vitrin = PartnerDealRepository.instance.vitrinDeals(
        now: DateTime(2026, 12, 21),
      );
      PartnerDeal? tapped;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PartnerVitrinCarousel(
              deals: vitrin,
              autoAdvanceDuration: const Duration(seconds: 2),
              onOpenDeal: (d) => tapped = d,
            ),
          ),
        ),
      );

      expect(find.text('Erciyes Mountain Resort & Termal'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Kozaklı Termal Otel & SPA'), findsOneWidget);

      await tester.tap(find.text('Kozaklı Termal Otel & SPA'));
      expect(tapped?.id, 'kozakli-termal');
    });

    testWidgets('PartnerVitrinCarousel shows golden apply slide when deals empty', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      var applied = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.6),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: PartnerVitrinCarousel(
              deals: const [],
              onOpenDeal: (_) {},
              onApplyTap: () => applied++,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Kampanyanız Burada Yer Alsın!'), findsOneWidget);
      await tester.tap(find.text('Hemen Başvur →'));
      expect(applied, 1);
    });

    testWidgets('ExploreHubScreen hides city filter when no active deals exist', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ExploreHubScreen(
            onOpenCampaigns: () {},
            onOpenGuides: () {},
            onOpenGuide: (_) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tüm İller'), findsNothing);
      expect(find.text('Kampanyanız Burada Yer Alsın!'), findsOneWidget);
    });

    testWidgets(
      'ExploreHubScreen shows vitrin deals in bottom list as well so list stays populated',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 915);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        PartnerDealRepository.instance.loadFromRawJsonForTest('''
{
  "guncelleme": "2026-12-22",
  "isbirlikleri": [
    {
      "id": "sadece-vitrin",
      "isletmeAdi": "Sadece Vitrin Tesisi",
      "il": "İstanbul",
      "ilce": "Üsküdar",
      "kategori": "restoran",
      "indirimBaslik": "%20 İndirim",
      "aciklama": "Sadece vitrin.",
      "indirimKodu": "",
      "sartlar": [],
      "gorseller": [],
      "vitrinMi": true,
      "listeSabitMi": false,
      "yildizliMi": false,
      "rozetMetni": "",
      "oncelik": 1,
      "whatsapp": "",
      "telefon": "",
      "webUrl": "",
      "aktif": true,
      "yayinBaslangic": "2026-12-01",
      "yayinBitis": "",
      "guncellemeTarihi": "2026-12-21"
    }
  ]
}
''');

        await tester.pumpWidget(
          MaterialApp(
            home: ExploreHubScreen(onOpenGuide: (_) {}),
          ),
        );
        await tester.pump();

        expect(find.text('Anlaşmalı İşletme Fırsatları'), findsOneWidget);
        expect(find.text('Sadece Vitrin Tesisi'), findsNWidgets(2));
      },
    );

    testWidgets('PartnerDealDetailScreen renders code copy & terms cleanly', (
      tester,
    ) async {
      String? copiedClipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      PartnerDealRepository.instance.loadFromRawJsonForTest(
        _samplePartnersJson,
      );
      final deal = PartnerDealRepository.instance.allDeals.first;

      await tester.pumpWidget(
        MaterialApp(home: PartnerDealDetailScreen(deal: deal)),
      );
      await tester.pump();

      expect(find.text('ROTAERC15'), findsOneWidget);
      expect(find.text('Doğrulanmış Ortak'), findsNothing);
      await tester.tap(find.text('Kopyala'));
      await tester.pump();
      expect(copiedClipboard, 'ROTAERC15');

      await tester.drag(find.byType(ListView).first, const Offset(0, -360));
      await tester.pump();
      expect(find.text('Hafta içi tüm odalarda geçerlidir'), findsOneWidget);
    });

    testWidgets('PartnerApplySheet validates and submits with 81-province picker', (
      tester,
    ) async {
      Map<String, dynamic>? submittedPayload;
      final client = MockClient((req) async {
        if (req.url == PartnerDealRepository.applicationPostUri) {
          submittedPayload = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'ok': true, 'id': 'ok-1'}), 201);
        }
        return http.Response('{}', 200);
      });
      PartnerDealRepository.instance.setHttpClientForTest(client);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: PartnerApplySheet())),
      );

      await tester.tap(find.text('Başvuruyu Gönder'));
      await tester.pump();
      expect(find.text('İşletme adını yazın'), findsOneWidget);
      expect(find.text('İl seçin'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'İşletme Adı *'),
        'Talas Konak',
      );

      // 81 İl seçicisini aç ve arama ile Kayseri seç
      await tester.tap(find.byKey(const ValueKey('partner_apply_il_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'İl ara (ör. İstanbul, Kayseri, Muğla)…',
        ),
        'kays',
      );
      await tester.pump();
      await tester.tap(find.text('Kayseri'));
      await tester.pumpAndSettle();

      // İlçe seçicisini aç ve Talas seç
      await tester.tap(find.byKey(const ValueKey('partner_apply_ilce_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'İlçe ara…'),
        'talas',
      );
      await tester.pump();
      await tester.tap(find.text('Talas'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sunulan İndirim / Fırsat *'),
        '%15 kahvaltı indirimi',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Telefon / WhatsApp *'),
        '0532 123 45 67',
      );

      await tester.ensureVisible(find.text('Başvuruyu Gönder'));
      await tester.tap(find.text('Başvuruyu Gönder'));
      await tester.pumpAndSettle();

      expect(find.text('Başvurunuz Alındı'), findsOneWidget);
      expect(submittedPayload?['il'], 'Kayseri');
      expect(submittedPayload?['ilce'], 'Talas');
    });

    testWidgets('ExploreHubScreen 320px dark mode renders without overflow', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      PartnerDealRepository.instance.loadFromRawJsonForTest(
        _samplePartnersJson,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.6),
            ),
            child: child!,
          ),
          home: ExploreHubScreen(
            onOpenCampaigns: () {},
            onOpenGuides: () {},
            onOpenGuide: (_) {},
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Öne Çıkan Vitrin Fırsatları'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Öne Çıkan Vitrin Fırsatları'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Erciyes Mountain Resort & Termal'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.scrollUntilVisible(
        find.text('Vitrin Yıldızı'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Vitrin Yıldızı'), findsWidgets);
      expect(find.text('ÖNE SABİTLİ'), findsWidgets);

      // Kategori filtresi Termal seçilince Kozaklı Termal listelenir
      await tester.scrollUntilVisible(
        find.text('Termal'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Termal'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Kozaklı Termal Otel & SPA'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Kozaklı Termal Otel & SPA'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
