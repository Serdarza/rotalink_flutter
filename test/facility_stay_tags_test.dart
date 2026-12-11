import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rotalink_flutter/data/facility_price_repository.dart';
import 'package:rotalink_flutter/map_location_state.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/services/facility_stay_tag_service.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';
import 'package:rotalink_flutter/widgets/facility_detail_card.dart';
import 'package:rotalink_flutter/widgets/facility_stay_tags_card.dart';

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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FacilityStayTagService.instance.resetForTest();
    FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
  });

  tearDown(() {
    FacilityStayTagService.instance.resetForTest();
    FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
  });

  group('FacilityStayTagService', () {
    test(
      'etiket oyları SharedPreferences ile saklanır, en fazla 3 izin verir ve mükerrer göndermez',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final incrementedDocs = <String>[];

        final snap1 = await FacilityStayTagService.instance.submitNewTags(
          _sampleFacility,
          {'temiz', 'kahvalti'},
          prefs: prefs,
          remoteIncrementForTest: (id) async => incrementedDocs.add(id),
        );
        expect(snap1.userVoted, {'temiz', 'kahvalti'});
        expect(snap1.counts['temiz'], 1);
        expect(snap1.counts['kahvalti'], 1);
        expect(incrementedDocs, hasLength(2));

        // Tekrar aynı + 2 yeni seçilirse toplam 3 sınırından yalnız ilk yeni eklenir.
        final snap2 = await FacilityStayTagService.instance.submitNewTags(
          _sampleFacility,
          {'temiz', 'otopark', 'wifi'},
          prefs: prefs,
          remoteIncrementForTest: (id) async => incrementedDocs.add(id),
        );
        expect(snap2.userVoted, {'temiz', 'kahvalti', 'otopark'});
        expect(incrementedDocs, hasLength(3));

        // Kota dolunca yeni ekleme yapılmaz.
        final snap3 = await FacilityStayTagService.instance.submitNewTags(
          _sampleFacility,
          {'merkezi'},
          prefs: prefs,
          remoteIncrementForTest: (id) async => incrementedDocs.add(id),
        );
        expect(snap3.userVoted, {'temiz', 'kahvalti', 'otopark'});
        expect(incrementedDocs, hasLength(3));

        // Bellek sıfırlansa da cihaz oyları SharedPreferences'tan geri yüklenir.
        FacilityStayTagService.instance.resetForTest();
        final reloaded = await FacilityStayTagService.instance.loadForFacility(
          _sampleFacility,
          prefs: prefs,
        );
        expect(reloaded.userVoted, {'temiz', 'kahvalti', 'otopark'});
        expect(reloaded.counts['temiz'], 1);
      },
    );

    test('topTags oylara göre azalan sırada en fazla 3 etiket döndürür', () {
      FacilityStayTagService.instance.seedCountsForTest(_sampleFacility, {
        'temiz': 18,
        'kahvalti': 12,
        'otopark': 9,
        'merkezi': 7,
        'wifi': 4,
      });

      final snap = FacilityStayTagService.instance.cachedSnapshot(
        _sampleFacility,
      );
      final top = snap.topTags(limit: 3);
      expect(top, hasLength(3));
      expect(top.map((e) => e.tag.id).toList(), [
        'temiz',
        'kahvalti',
        'otopark',
      ]);
      expect(snap.nonZeroTagCount, 5);
    });
  });

  group('Widget Tests', () {
    testWidgets(
      'FacilityStayTagsCard boş durumda + Kaldım gösterir ve bottom sheet ile oy verdirir',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 915);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildRotalinkTheme(),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('tr', 'TR')],
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(12),
                child: FacilityStayTagsCard(facility: _sampleFacility),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Misafir deneyimi'), findsOneWidget);
        expect(find.text('+ Kaldım'), findsOneWidget);
        expect(find.textContaining('5 saniyede'), findsOneWidget);

        await tester.tap(find.text('+ Kaldım'));
        await tester.pumpAndSettle();

        expect(find.text('Burada kaldınız mı?'), findsOneWidget);
        expect(find.text('0 / 3'), findsOneWidget);

        await tester.tap(find.text('Temiz oda'));
        await tester.tap(find.text('Kahvaltı iyi'));
        await tester.pumpAndSettle();
        expect(find.text('2 / 3'), findsOneWidget);

        await tester.tap(find.text('Deneyimi Paylaş'));
        await tester.pumpAndSettle();

        expect(find.text('Ekle (2/3)'), findsOneWidget);
        expect(find.text('Temiz oda · 1'), findsOneWidget);
        expect(find.text('Kahvaltı iyi · 1'), findsOneWidget);
        expect(find.textContaining('paylaşıldı'), findsOneWidget);
      },
    );

    testWidgets(
      '5 etiket oylu tesiste ana kartta yalnız ilk 3 + "+2 diğer" gösterir ve 320px dark modda taşmaz',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        FacilityStayTagService.instance.seedCountsForTest(_sampleFacility, {
          'temiz': 18,
          'kahvalti': 12,
          'otopark': 9,
          'merkezi': 7,
          'wifi': 4,
        });

        final location = MapLocationState()
          ..update(const LatLng(39.9, 32.8), true);
        addTearDown(location.dispose);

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
        final cardFinder = find.byType(FacilityStayTagsCard);
        await tester.scrollUntilVisible(
          cardFinder,
          120,
          scrollable: find
              .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Temiz oda · 18'), findsOneWidget);
        expect(find.text('Kahvaltı iyi · 12'), findsOneWidget);
        expect(find.text('Otopark var · 9'), findsOneWidget);
        expect(find.text('Merkezi konum · 7'), findsNothing);
        expect(find.text('+2 diğer'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
