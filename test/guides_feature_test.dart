import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rotalink_flutter/data/firebase_rota_repository.dart';
import 'package:rotalink_flutter/data/guide_engagement_store.dart';
import 'package:rotalink_flutter/data/guide_repository.dart';
import 'package:rotalink_flutter/models/guide_item.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/screens/explore_hub_screen.dart';
import 'package:rotalink_flutter/screens/guide_detail_screen.dart';
import 'package:rotalink_flutter/screens/guides_hub_screen.dart';
import 'package:rotalink_flutter/widgets/home_guides_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRotaRepository extends FirebaseRotaRepository {
  _FakeRotaRepository(this._state);

  final RotaDataState _state;

  @override
  RotaDataState? get currentState => _state;

  @override
  Stream<RotaDataState> watchRoot() => Stream.value(_state);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GuideRepository.instance.clearForTest();
    GuideEngagementStore.instance.resetForTest();
  });

  tearDown(() {
    GuideRepository.instance.clearForTest();
    GuideEngagementStore.instance.resetForTest();
  });

  group('GuideItem & GuideRepository', () {
    test('aktif, yayinBaslangic ve yayinBitis tarih araligina gore filtreler', () {
      final now = DateTime(2026, 12, 11);

      const inactive = GuideItem(
        id: '1',
        kategori: GuideCategory.rota,
        baslik: 'Pasif',
        aktif: false,
      );
      expect(inactive.isVisibleAt(now), isFalse);

      final future = GuideItem(
        id: '2',
        kategori: GuideCategory.rota,
        baslik: 'Gelecek',
        yayinBaslangic: DateTime(2026, 12, 20),
      );
      expect(future.isVisibleAt(now), isFalse);

      final expired = GuideItem(
        id: '3',
        kategori: GuideCategory.rota,
        baslik: 'Suresi Biten',
        yayinBitis: DateTime(2026, 12, 10),
      );
      expect(expired.isVisibleAt(now), isFalse);

      final activeRange = GuideItem(
        id: '4',
        kategori: GuideCategory.belediye,
        baslik: 'Yayinda',
        yayinBaslangic: DateTime(2026, 12, 1),
        yayinBitis: DateTime(2026, 12, 31),
      );
      expect(activeRange.isVisibleAt(now), isTrue);

      const openEnded = GuideItem(
        id: '5',
        kategori: GuideCategory.kamu,
        baslik: 'Suresiz',
      );
      expect(openEnded.isVisibleAt(now), isTrue);
    });

    test('JSON parse oncelige gore siralar ve guvensiz URLleri temizler', () {
      GuideRepository.instance.loadFromRawJsonForTest('''
      {
        "rehberler": [
          {
            "id": "b",
            "kategori": "belediye",
            "baslik": "Ikinci",
            "oncelik": 20,
            "resmiLink": "javascript:alert(1)"
          },
          {
            "id": "a",
            "kategori": "rota",
            "baslik": "Birinci",
            "oncelik": 5,
            "resmiLink": "https://ebilet.tcddtasimacilik.gov.tr"
          },
          {
            "id": "",
            "baslik": "Gecersiz"
          }
        ]
      }
      ''');

      final items = GuideRepository.instance.activeGuides();
      expect(items.length, 2);
      expect(items.first.id, 'a');
      expect(items.first.resmiLink, 'https://ebilet.tcddtasimacilik.gov.tr');
      expect(items.last.id, 'b');
      expect(items.last.resmiLink, isEmpty);
    });

    test('gomulu assets/data/rehberler.json dosyasi gecerli 4 rehber icerir ve oncelik=10 tasir', () {
      final raw = File('assets/data/rehberler.json').readAsStringSync();
      final parsed = GuideItem.parseListFromRoot(jsonDecode(raw));
      expect(parsed.length, 4);
      expect(parsed.any((g) => g.id == 'belediye-ucretsiz-halk-plajlari'), isFalse);
      expect(parsed.every((g) => g.oncelik == 10), isTrue);
    });

    test('oncelik verilmeyen yeni tarihli haber otomatik en basta yer alir', () {
      GuideRepository.instance.loadFromRawJsonForTest('''
      {
        "rehberler": [
          {
            "id": "eski-baslangic",
            "kategori": "rota",
            "baslik": "Eski Rehber",
            "guncellemeTarihi": "2026-12-11",
            "oncelik": 10
          },
          {
            "id": "yeni-haber",
            "kategori": "belediye",
            "baslik": "Yeni Haber",
            "guncellemeTarihi": "2026-12-15"
          },
          {
            "id": "sabitle",
            "kategori": "kamu",
            "baslik": "Sabit Duyuru",
            "guncellemeTarihi": "2026-12-01",
            "oncelik": 1
          }
        ]
      }
      ''');

      final items = GuideRepository.instance.activeGuides();
      expect(items.map((e) => e.id).toList(), [
        'sabitle',
        'yeni-haber',
        'eski-baslangic',
      ]);
    });
  });

  group('Guides UI widgets', () {
    const sampleJson = '''
    {
      "rehberler": [
        {
          "id": "dogu",
          "kategori": "rota",
          "baslik": "Doğu Ekspresi Rehberi",
          "altBaslik": "Ankara Kars tren hatti ozeti.",
          "rozet": "Özel Rota",
          "ucretsizMi": false,
          "oncelik": 1,
          "resmiLink": "https://ebilet.tcddtasimacilik.gov.tr",
          "bagliIller": ["Kars", "Erzurum"],
          "ozetKutular": [
            {"etiket": "Hat", "deger": "Ankara - Kars"}
          ],
          "maddeler": [
            "Ana Hat ve Turistik farkini kontrol edin."
          ]
        },
        {
          "id": "plaj",
          "kategori": "belediye",
          "baslik": "Ücretsiz Halk Plajları",
          "altBaslik": "Belediye plajlari.",
          "rozet": "Ücretsiz Hizmet",
          "ucretsizMi": true,
          "oncelik": 2,
          "bagliIller": ["Antalya"],
          "ozetKutular": [],
          "maddeler": ["Giris ucretsizdir."]
        }
      ]
    }
    ''';

    testWidgets('HomeGuidesStrip bosken gizlenir, yuklenince kartlari ve callbackleri calistirir', (
      tester,
    ) async {
      var openedAll = 0;
      GuideItem? openedGuide;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeGuidesStrip(
              onOpenAll: () => openedAll++,
              onOpenGuide: (g) => openedGuide = g,
            ),
          ),
        ),
      );

      expect(find.text('Rehberler & Ücretsiz İmkânlar'), findsNothing);

      GuideRepository.instance.loadFromRawJsonForTest(sampleJson);
      await tester.pump();

      expect(find.text('Rehberler & Ücretsiz İmkânlar'), findsOneWidget);
      expect(find.text('Doğu Ekspresi Rehberi'), findsOneWidget);
      expect(find.text('Ücretsiz Halk Plajları'), findsOneWidget);

      await tester.tap(find.text('Tümünü gör →'));
      expect(openedAll, 1);

      await tester.tap(find.text('Doğu Ekspresi Rehberi'));
      expect(openedGuide?.id, 'dogu');
    });

    testWidgets('GuidesHubScreen kategori filtreler ve topluluk onerisini tetikler', (
      tester,
    ) async {
      GuideRepository.instance.loadFromRawJsonForTest(sampleJson);
      var suggested = 0;
      final fakeRepo = _FakeRotaRepository(const RotaDataState());

      await tester.pumpWidget(
        MaterialApp(
          home: GuidesHubScreen(
            repository: fakeRepo,
            onOpenProvince: (_) {},
            onOpenSuggestion: () => suggested++,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Doğu Ekspresi Rehberi'), findsOneWidget);
      expect(find.text('Ücretsiz Halk Plajları'), findsOneWidget);

      await tester.tap(find.text('Ücretsiz Belediye'));
      await tester.pump();

      expect(find.text('Doğu Ekspresi Rehberi'), findsNothing);
      expect(find.text('Ücretsiz Halk Plajları'), findsOneWidget);

      await tester.ensureVisible(find.text('Ücretsiz Hizmet Öner'));
      await tester.tap(find.text('Ücretsiz Hizmet Öner'));
      expect(suggested, 1);
    });

    testWidgets('GuideDetailScreen il koprusunu, kaydetmeyi ve begeniyi calistirir', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      GuideRepository.instance.loadFromRawJsonForTest(sampleJson);
      final guide = GuideRepository.instance.activeGuides().first;
      String? jumpedProvince;

      final fakeRepo = _FakeRotaRepository(
        const RotaDataState(
          initialLoadCompleted: true,
          misafirhaneler: [
            Misafirhane(
              isim: 'Kars Öğretmenevi',
              il: 'Kars',
              adres: 'Merkez',
              telefon: '0474 223 00 00',
              latitude: 40.6,
              longitude: 43.1,
              tip: 'Öğretmenevi',
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GuideDetailScreen(
            guide: guide,
            repository: fakeRepo,
            onOpenProvince: (il) => jumpedProvince = il,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1 Dakikada Özet'), findsOneWidget);
      expect(find.text('Ankara - Kars'), findsOneWidget);
      expect(find.text('Kars (1 tesis) →'), findsOneWidget);

      await tester.ensureVisible(find.text('Kars (1 tesis) →'));
      await tester.tap(find.text('Kars (1 tesis) →'));
      expect(jumpedProvince, 'Kars');

      await tester.ensureVisible(find.text('Kaydet'));
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      expect(GuideEngagementStore.instance.isSaved('dogu'), isTrue);
      expect(find.text('Kayıtlı'), findsOneWidget);

      await tester.tap(find.text('Faydalı'));
      await tester.pump();
      expect(GuideEngagementStore.instance.isLiked('dogu'), isTrue);
      expect(find.text('Faydalı ✓'), findsOneWidget);
    });

    testWidgets('ExploreHubScreen 3 sekmeyi ayni ust baslik altinda tek tikla degistirir', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      GuideRepository.instance.loadFromRawJsonForTest(sampleJson);
      GuideItem? openedGuide;
      var openedSuggestion = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ExploreHubScreen(
            onOpenGuide: (g) => openedGuide = g,
            onOpenSuggestion: () => openedSuggestion++,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Fırsatlar'), findsOneWidget);
      expect(find.text('Kampanyalar'), findsOneWidget);
      expect(find.text('Rehberler'), findsOneWidget);

      // Kampanyalar sekmesi aynı ekranda kalır, üstteki 3 sekme kaybolmaz
      await tester.tap(find.text('Kampanyalar'));
      await tester.pump();
      expect(find.text('Fırsatlar'), findsOneWidget);
      expect(find.text('Kampanyalar'), findsOneWidget);
      expect(find.text('Rehberler'), findsOneWidget);

      // Geri tüketimi önce Fırsatlar sekmesine döndürür
      expect(ExploreHubScreen.tryConsumeBack?.call(), isTrue);
      await tester.pump();
      expect(ExploreHubScreen.tryConsumeBack?.call(), isFalse);

      // Rehberler sekmesi ara kart göstermeden doğrudan rehber listesini açar
      await tester.tap(find.text('Rehberler'));
      await tester.pump();

      expect(find.text('Doğu Ekspresi Rehberi'), findsOneWidget);
      await tester.ensureVisible(find.text('Doğu Ekspresi Rehberi'));
      await tester.tap(find.text('Doğu Ekspresi Rehberi'));
      expect(openedGuide?.id, 'dogu');
      expect(openedSuggestion, 0);
    });
  });
}
