import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rotalink_flutter/data/facility_follow_store.dart';
import 'package:rotalink_flutter/data/facility_price_repository.dart';
import 'package:rotalink_flutter/data/facility_reservation_repository.dart';
import 'package:rotalink_flutter/data/kamp_repository.dart';
import 'package:rotalink_flutter/map_location_state.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/screens/favorites_hub_screen.dart';
import 'package:rotalink_flutter/services/facility_follow_notifier.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';
import 'package:rotalink_flutter/widgets/facility_detail_card.dart';

const _sampleFacility = Misafirhane(
  isim: 'Ankara Öğretmenevi',
  il: 'Ankara',
  ilce: 'Çankaya',
  adres: 'Test Mah. No:1',
  telefon: '03120000000',
  latitude: 39.92,
  longitude: 32.85,
  tip: 'Öğretmenevi',
);

KampAlani _sampleCamp({String ucret = 'ucretli', double? fiyat = 450}) =>
    KampAlani(
      id: 'camp_abant_1',
      ad: 'Abant Gölü Kamp Alanı',
      il: 'Bolu',
      ilce: 'Mudurnu',
      enlem: 40.6,
      boylam: 31.28,
      ucret: ucret,
      fiyat: fiyat,
      fiyatBirim: 'gecelik',
      kampTuru: 'orman_parki',
      sonKontrol: DateTime(2026, 6, 1),
      dogrulama: 'resmi',
      kaynakUrl: Uri.parse('https://example.com/kamp'),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FacilityFollowStore.instance.resetForTest();
    FacilityFollowNotifier.instance.stopForTest();
    FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
    FacilityReservationRepository.instance.clearForTest();
    KampRepository.instance.items.value = const [];
  });

  tearDown(() {
    FacilityFollowStore.instance.resetForTest();
    FacilityFollowNotifier.instance.stopForTest();
    FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
    FacilityReservationRepository.instance.clearForTest();
    KampRepository.instance.items.value = const [];
  });

  group('FacilityFollowStore & Diff Engine', () {
    test('tesis takip ekleme, kaldırma ve kalıcılık', () async {
      final prefs = await SharedPreferences.getInstance();
      final res1 = await FacilityFollowStore.instance.toggleFacility(
        _sampleFacility,
        prefs: prefs,
      );
      expect(res1, FollowToggleResult.followed);
      expect(
        FacilityFollowStore.instance.isFollowed(
          FacilityFollowStore.facilityId(_sampleFacility),
        ),
        isTrue,
      );

      // Bellek sıfırlanıp SharedPreferences'tan tekrar okunabilmeli.
      FacilityFollowStore.instance.resetForTest();
      await FacilityFollowStore.instance.ensureLoaded(prefs: prefs);
      expect(
        FacilityFollowStore.instance.isFollowed(
          FacilityFollowStore.facilityId(_sampleFacility),
        ),
        isTrue,
      );

      final res2 = await FacilityFollowStore.instance.toggleFacility(
        _sampleFacility,
        prefs: prefs,
      );
      expect(res2, FollowToggleResult.unfollowed);
      expect(FacilityFollowStore.instance.items.value, isEmpty);
    });

    test('maksimum takip limiti aşıldığında limitReached döner', () async {
      final prefs = await SharedPreferences.getInstance();
      for (var i = 0; i < FacilityFollowStore.maxFollowed; i++) {
        final r = await FacilityFollowStore.instance.toggleFacility(
          Misafirhane(
            isim: 'Tesis $i',
            il: 'Ankara',
            ilce: 'Merkez',
            adres: '',
            telefon: '',
            latitude: 39.9,
            longitude: 32.8,
            tip: 'Misafirhane',
          ),
          prefs: prefs,
        );
        expect(r, FollowToggleResult.followed);
      }

      final overflow = await FacilityFollowStore.instance.toggleFacility(
        _sampleFacility,
        prefs: prefs,
      );
      expect(overflow, FollowToggleResult.limitReached);
      expect(
        FacilityFollowStore.instance.items.value.length,
        FacilityFollowStore.maxFollowed,
      );
    });

    test(
      'null taban ilk senkronizasyonda sessizce alınır, sonraki fiyat ve rezervasyon farkında bildirim üretilir',
      () async {
        final prefs = await SharedPreferences.getInstance();
        const itemId = 'facility:Ankara\u0001Ankara Öğretmenevi';
        final seeded = FollowedItem(
          id: itemId,
          kind: FollowedKind.facility,
          il: 'Ankara',
          ilce: 'Çankaya',
          isim: 'Ankara Öğretmenevi',
          tip: 'Öğretmenevi',
          followedAtMs: 1000,
          priceSignature: null,
          reservationSignature: null,
        );
        await FacilityFollowStore.instance.applyUpdates(
          {itemId: seeded},
          prefs: prefs,
        );

        final notifications = <(String, String)>[];

        // 1. Fiyat ve rezervasyon ilk kez geliyor (önceden null baseline) -> bildirim yok.
        FacilityPriceRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'fiyat_sivil': '1.000 TL',
                'fiyat_kamu_personeli': '750 TL',
              },
            ],
          }),
        );
        FacilityReservationRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'eposta': 'info@example.com',
              },
            ],
          }),
        );

        final first = await FacilityFollowNotifier.instance.checkNow(
          prefs: prefs,
          onNotifyForTest: (t, b) async => notifications.add((t, b)),
        );
        expect(first, isEmpty);
        expect(notifications, isEmpty);
        expect(FacilityFollowStore.instance.unreadCount.value, 0);

        // 2. Fiyat güncellenir + online rezervasyon linki eklenir -> bildirim üretilir.
        FacilityPriceRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'fiyat_sivil': '1.250 TL',
                'fiyat_kamu_personeli': '900 TL',
              },
            ],
          }),
        );
        FacilityReservationRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'eposta': 'info@example.com',
                'rezervasyonUrl': 'https://rezervasyon.example.com',
              },
            ],
          }),
        );

        final second = await FacilityFollowNotifier.instance.checkNow(
          prefs: prefs,
          onNotifyForTest: (t, b) async => notifications.add((t, b)),
        );
        expect(second, hasLength(1));
        expect(notifications, hasLength(1));
        expect(notifications.single.$1, contains('Ankara Öğretmenevi'));
        expect(
          notifications.single.$2,
          contains('Fiyat tarifesi güncellendi'),
        );
        expect(
          notifications.single.$2,
          contains('Online rezervasyon eklendi'),
        );
        expect(FacilityFollowStore.instance.unreadCount.value, 1);

        // 3. Aynı veri tekrar kontrol edildiğinde çift bildirim atılmaz.
        final third = await FacilityFollowNotifier.instance.checkNow(
          prefs: prefs,
          onNotifyForTest: (t, b) async => notifications.add((t, b)),
        );
        expect(third, isEmpty);
        expect(notifications, hasLength(1));

        // 4. Okundu işaretlenince unreadCount 0 olur.
        await FacilityFollowStore.instance.markRead(itemId, prefs: prefs);
        expect(FacilityFollowStore.instance.unreadCount.value, 0);
      },
    );

    test(
      'önceden fiyat yokken yeni fiyat ve WhatsApp eklendiğinde bildirim üretilir',
      () async {
        final prefs = await SharedPreferences.getInstance();
        // Katalog hazır ama tesiste fiyat yok (priceSignature == '').
        FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
        await FacilityFollowStore.instance.toggleFacility(
          _sampleFacility,
          prefs: prefs,
        );

        final notifications = <(String, String)>[];
        FacilityPriceRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'fiyat_sivil': '1.000 TL',
              },
            ],
          }),
        );

        final changed = await FacilityFollowNotifier.instance.checkNow(
          prefs: prefs,
          onNotifyForTest: (t, b) async => notifications.add((t, b)),
        );
        expect(changed, hasLength(1));
        expect(
          changed.single.lastUpdateSummary,
          'Güncel fiyat bilgisi eklendi',
        );
        expect(notifications, hasLength(1));
      },
    );

    test('kamp ücreti güncellendiğinde fark tespit edilir', () async {
      final prefs = await SharedPreferences.getInstance();
      final campInitial = _sampleCamp(ucret: 'ucretli', fiyat: 450);
      KampRepository.instance.items.value = [campInitial];

      await FacilityFollowStore.instance.toggleCamp(campInitial, prefs: prefs);
      final notifications = <(String, String)>[];

      KampRepository.instance.items.value = [
        _sampleCamp(ucret: 'ucretli', fiyat: 600),
      ];

      final changed = await FacilityFollowNotifier.instance.checkNow(
        prefs: prefs,
        onNotifyForTest: (t, b) async => notifications.add((t, b)),
      );
      expect(changed, hasLength(1));
      expect(changed.single.lastUpdateSummary, 'Kamp ücreti güncellendi');
      expect(notifications.single.$1, contains('Abant Gölü Kamp Alanı'));
      expect(notifications.single.$2, 'Kamp ücreti güncellendi');
    });
  });

  group('Widget Tests', () {
    testWidgets(
      'FacilityDetailCard Takip Et zili tıklandığında takibe alır ve dar karanlık modda taşmaz',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final location = MapLocationState()
          ..update(const LatLng(39.9, 32.8), true);
        addTearDown(location.dispose);

        // Normal genişlikte "Takip et" etiketi görünür.
        tester.view.physicalSize = const Size(412, 915);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildRotalinkTheme(),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('tr', 'TR')],
            home: Scaffold(
              body: FacilityDetailCard(
                misafirhane: _sampleFacility,
                mapLocationState: location,
                isFavorite: false,
                onBack: () {},
                onCall: () {},
                onShare: () {},
                onFavorite: () {},
                onInspect: () {},
                onReview: () {},
                onShowOnMap: () {},
                onRequestLocation: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Takip et'), findsOneWidget);
        expect(
          find.text('Fiyat veya rezervasyon değişince bildirim al'),
          findsOneWidget,
        );

        await tester.tap(find.text('Takip et'));
        await tester.pumpAndSettle();

        expect(find.text('Takipte'), findsOneWidget);
        expect(
          find.text('Fiyat ve rezervasyon bildirimleri açık'),
          findsOneWidget,
        );
        expect(
          find.textContaining('takibe alındı'),
          findsOneWidget,
        );
        expect(
          FacilityFollowStore.instance.isFollowed(
            FacilityFollowStore.facilityId(_sampleFacility),
          ),
          isTrue,
        );

        // 320px dar ekranda ve 1.6x yazı ölçeğinde taşma olmaz.
        tester.view.physicalSize = const Size(320, 900);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildRotalinkDarkTheme(),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('tr', 'TR')],
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(
                body: FacilityDetailCard(
                  misafirhane: _sampleFacility,
                  mapLocationState: location,
                  isFavorite: false,
                  onBack: () {},
                  onCall: () {},
                  onShare: () {},
                  onFavorite: () {},
                  onInspect: () {},
                  onReview: () {},
                  onShowOnMap: () {},
                  onRequestLocation: () async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FavoritesHubScreen Takiptekiler sekmesinde tesis ve kampı gösterir, okundu işaretler',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        FacilityPriceRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'fiyat_sivil': '900 TL',
              },
            ],
          }),
        );
        await FacilityFollowStore.instance.toggleFacility(
          _sampleFacility,
          prefs: prefs,
        );
        final camp = _sampleCamp();
        KampRepository.instance.items.value = [camp];
        await FacilityFollowStore.instance.toggleCamp(camp, prefs: prefs);

        // Fiyat güncellemesi simüle edelim.
        FacilityPriceRepository.instance.applyJsonString(
          jsonEncode({
            'tesisler': [
              {
                'il': 'Ankara',
                'isim': 'Ankara Öğretmenevi',
                'fiyat_sivil': '1.200 TL',
              },
            ],
          }),
        );
        await FacilityFollowNotifier.instance.checkNow(
          prefs: prefs,
          allowNotify: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildRotalinkTheme(),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('tr', 'TR')],
            home: FavoritesHubScreen(
              onBack: () {},
              onOpenMap: () {},
              onExplore: () {},
              initialTab: FavoritesHubTab.followed,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ankara Öğretmenevi'), findsOneWidget);
        expect(find.text('Abant Gölü Kamp Alanı'), findsOneWidget);
        expect(find.text('Yeni güncelleme'), findsOneWidget);
        expect(find.text('Fiyat tarifesi güncellendi'), findsOneWidget);
        expect(find.text('Okundu işaretle'), findsOneWidget);

        await tester.tap(find.text('Okundu işaretle'));
        await tester.pumpAndSettle();

        expect(FacilityFollowStore.instance.unreadCount.value, 0);
        expect(find.text('Yeni güncelleme'), findsNothing);
      },
    );
  });
}
