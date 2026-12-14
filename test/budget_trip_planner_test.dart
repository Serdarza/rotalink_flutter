import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rotalink_flutter/data/facility_price_repository.dart';
import 'package:rotalink_flutter/data/facility_reservation_repository.dart';
import 'package:rotalink_flutter/data/firebase_rota_repository.dart';
import 'package:rotalink_flutter/data/fuel_price_repository.dart';
import 'package:rotalink_flutter/data/guide_repository.dart';
import 'package:rotalink_flutter/data/kamp_repository.dart';
import 'package:rotalink_flutter/models/gezi_yemek_item.dart';
import 'package:rotalink_flutter/models/guide_item.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/screens/budget_trip_wizard_screen.dart';
import 'package:rotalink_flutter/services/budget_trip_planner.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';
import 'package:rotalink_flutter/utils/best_value_facility.dart';
import 'package:rotalink_flutter/widgets/budget_trip_home_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubRepository extends FirebaseRotaRepository {
  _StubRepository(this._state);

  final RotaDataState _state;

  @override
  RotaDataState get currentState => _state;

  @override
  Stream<RotaDataState> watchRoot() => Stream.value(_state);
}

RotaDataState _sampleData() {
  const ankara = Misafirhane(
    isim: 'Ankara Başkent Öğretmenevi',
    il: 'Ankara',
    ilce: 'Yenimahalle',
    adres: 'Ankara Merkez',
    telefon: '0312 111 11 11',
    latitude: 39.9334,
    longitude: 32.8597,
    tip: 'Öğretmenevi',
  );
  const eskiOgretmen = Misafirhane(
    isim: 'Eskişehir Öğretmenevi',
    il: 'Eskişehir',
    ilce: 'Odunpazarı',
    adres: 'Odunpazarı',
    telefon: '0222 222 22 22',
    latitude: 39.7767,
    longitude: 30.5206,
    tip: 'Öğretmenevi',
    rezervasyonUrl: 'https://eskisehir.example.gov.tr/rez',
  );
  const eskiPolis = Misafirhane(
    isim: 'Eskişehir Polisevi',
    il: 'Eskişehir',
    ilce: 'Tepebaşı',
    adres: 'Tepebaşı',
    telefon: '0222 333 33 33',
    latitude: 39.7800,
    longitude: 30.5100,
    tip: 'Polisevi',
  );
  const boluOgretmen = Misafirhane(
    isim: 'Bolu Öğretmenevi',
    il: 'Bolu',
    ilce: 'Merkez',
    adres: 'Bolu Merkez',
    telefon: '0374 444 44 44',
    latitude: 40.7392,
    longitude: 31.6089,
    tip: 'Öğretmenevi',
  );
  const karabukOrduevi = Misafirhane(
    isim: 'Safranbolu Orduevi',
    il: 'Karabük',
    ilce: 'Safranbolu',
    adres: 'Safranbolu',
    telefon: '0370 555 55 55',
    latitude: 41.2508,
    longitude: 32.6942,
    tip: 'Orduevi',
  );
  const antalyaOtel = Misafirhane(
    isim: 'Antalya Uygulama Oteli',
    il: 'Antalya',
    ilce: 'Muratpaşa',
    adres: 'Muratpaşa',
    telefon: '0242 666 66 66',
    latitude: 36.8969,
    longitude: 30.7133,
    tip: 'Uygulama Oteli',
  );

  const facilities = [
    ankara,
    eskiOgretmen,
    eskiPolis,
    boluOgretmen,
    karabukOrduevi,
    antalyaOtel,
  ];

  return const RotaDataState(
    initialLoadCompleted: true,
    misafirhaneler: facilities,
    aramaIcinTumTesisler: facilities,
    gezi: [
      GeziYemekItem(
        il: 'Eskişehir',
        isim: 'Odunpazarı Evleri',
        adres: 'Odunpazarı',
        aciklama: 'Tarihi evler',
      ),
      GeziYemekItem(
        il: 'Eskişehir',
        isim: 'Sazova Parkı',
        adres: 'Tepebaşı',
        aciklama: 'Bilim ve Kültür Parkı',
      ),
      GeziYemekItem(
        il: 'Bolu',
        isim: 'Abant Gölü',
        adres: 'Bolu',
        aciklama: 'Tabiat Parkı',
      ),
    ],
    yemek: [
      GeziYemekItem(
        il: 'Eskişehir',
        isim: 'Çibörek',
        adres: 'Merkez',
        aciklama: 'Yöresel',
      ),
    ],
  );
}

String _samplePricesJson() {
  return jsonEncode({
    'tesisler': [
      {
        'il': 'Ankara',
        'isim': 'Ankara Başkent Öğretmenevi',
        'fiyat_kamu_personeli': '600 TL',
        'fiyat_sivil': '800 TL',
      },
      {
        'il': 'Eskişehir',
        'isim': 'Eskişehir Öğretmenevi',
        'fiyat_kurum_personeli': '380 TL',
        'fiyat_kamu_personeli': '500 TL',
        'fiyat_sivil': '700 TL',
      },
      {
        'il': 'Eskişehir',
        'isim': 'Eskişehir Polisevi',
        'fiyat_kurum_personeli': '420 TL',
        'fiyat_kamu_personeli': '650 TL',
        'fiyat_sivil': '900 TL',
      },
      {
        'il': 'Bolu',
        'isim': 'Bolu Öğretmenevi',
        'fiyat_kurum_personeli': '430 TL',
        'fiyat_kamu_personeli': '550 TL',
        'fiyat_sivil': '750 TL',
      },
      {
        'il': 'Karabük',
        'isim': 'Safranbolu Orduevi',
        'fiyat_kurum_personeli': '350 TL',
        'fiyat_kamu_personeli': '400 TL',
        'fiyat_sivil': '400 TL',
      },
      {
        'il': 'Antalya',
        'isim': 'Antalya Uygulama Oteli',
        'fiyat_kamu_personeli': '2500 TL',
        'fiyat_sivil': '3200 TL',
      },
    ],
  });
}

List<GuideItem> _sampleGuides() => const [
  GuideItem(
    id: 'eskisehir-ucretsiz',
    kategori: GuideCategory.belediye,
    baslik: 'Eskişehir Kent Lokantaları',
    rozet: 'Ücretsiz / Uygun',
    ucretsizMi: true,
    bagliIller: ['Eskişehir'],
  ),
];

List<KampAlani> _sampleCamps() => [
  KampAlani(
    id: 'bolu-1',
    ad: 'Yedigöller Kamp',
    il: 'Bolu',
    enlem: 40.94,
    boylam: 31.74,
    ucret: 'Ücretli',
    kampTuru: 'Orman',
    sonKontrol: DateTime(2026, 1, 1),
    dogrulama: 'resmi',
    kaynakUrl: Uri.parse('https://example.gov.tr'),
  ),
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BudgetTripWizardSession.reset();
    FuelPriceRepository.instance.resetForTest();
    FacilityPriceRepository.instance.applyJsonString(_samplePricesJson());
    FacilityReservationRepository.instance.applyJsonString('{"tesisler":[]}');
    KampRepository.instance.applyJsonString('{"kamplar":[]}');
    GuideRepository.instance.loadFromRawJsonForTest('{"rehberler":[]}');
  });

  tearDown(() {
    BudgetTripWizardSession.reset();
    FuelPriceRepository.instance.resetForTest();
    FacilityPriceRepository.instance.applyJsonString('{"tesisler":[]}');
    FacilityReservationRepository.instance.applyJsonString('{"tesisler":[]}');
    KampRepository.instance.applyJsonString('{"kamplar":[]}');
    GuideRepository.instance.loadFromRawJsonForTest('{"rehberler":[]}');
  });

  group('BudgetTripPlanner', () {
    test('çıkış ilini hariç tutar, sivil profilde orduevini eler ve yakıtı hesaplar', () {
      final result = BudgetTripPlanner.buildPlan(
        query: const BudgetTripQuery(
          departureProvince: 'Ankara',
          nights: 2,
          adults: 2,
          totalBudgetTl: 6500,
          profile: BestValueBasis.sivil,
          transport: BudgetTransportMode.car,
        ),
        data: _sampleData(),
        activeGuides: _sampleGuides(),
        camps: _sampleCamps(),
      );

      final provinces = result.packages.map((p) => p.province).toList();
      expect(provinces, isNot(contains('Ankara')));
      expect(provinces, isNot(contains('Karabük'))); // Orduevi sivil elendi
      expect(provinces, isNot(contains('Antalya'))); // Bütçe üstü
      expect(provinces, containsAll(['Eskişehir', 'Bolu']));

      final eski = result.packages.firstWhere((p) => p.province == 'Eskişehir');
      // 700 TL * 2 kişi * 2 gece = 2.800 TL konaklama + gidiş-dönüş yakıt > 0
      expect(eski.stayCost, 2800);
      expect(eski.roundTripFuelCost, greaterThan(0));
      expect(eski.estimatedTotal, eski.stayCost + eski.roundTripFuelCost);
      expect(eski.estimatedTotal, lessThanOrEqualTo(6500));
      expect(eski.otherFacilitiesInProvince, 1);
      expect(eski.geziHighlights, contains('Odunpazarı Evleri'));
      expect(eski.relatedGuides.map((g) => g.id), contains('eskisehir-ucretsiz'));

      final bolu = result.packages.firstWhere((p) => p.province == 'Bolu');
      expect(bolu.campCount, 1);
    });

    test('yalnızca konaklama modunda yakıtı 0 TL alır', () {
      final result = BudgetTripPlanner.buildPlan(
        query: const BudgetTripQuery(
          departureProvince: 'Ankara',
          nights: 2,
          adults: 2,
          totalBudgetTl: 3000,
          profile: BestValueBasis.kamu,
          transport: BudgetTransportMode.lodgingOnly,
        ),
        data: _sampleData(),
        activeGuides: const [],
        camps: const [],
      );

      expect(result.packages, isNotEmpty);
      for (final pkg in result.packages) {
        expect(pkg.roundTripFuelCost, 0);
        expect(pkg.estimatedTotal, pkg.stayCost);
      }
      // Orduevi genel kamu profilinde de (yalnızca TSK personeli) dışarıda tutulur.
      expect(result.packages.any((p) => p.province == 'Karabük'), isFalse);
      // Eskişehir (500 * 2 * 2 = 2000 TL) ve Bolu (550 * 2 * 2 = 2200 TL) dahil olur.
      expect(
        result.packages.map((p) => p.province),
        containsAll(['Eskişehir', 'Bolu']),
      );
    });

    test('bütçeye uyan tesis yoksa en ucuz bütçe üstü toplamı döndürür', () {
      final result = BudgetTripPlanner.buildPlan(
        query: const BudgetTripQuery(
          departureProvince: 'Ankara',
          nights: 2,
          adults: 2,
          totalBudgetTl: 1000,
          profile: BestValueBasis.sivil,
          transport: BudgetTransportMode.lodgingOnly,
        ),
        data: _sampleData(),
        activeGuides: const [],
        camps: const [],
      );

      expect(result.packages, isEmpty);
      expect(result.totalMatchingFacilities, 0);
      // En ucuz sivil konaklama: Eskişehir Öğretmenevi 700 * 2 * 2 = 2800 TL.
      expect(result.cheapestOverBudgetTotal, 2800);
    });

    test('maskedFacilityName tesis tipini koruyarak adı gizler', () {
      final facility = _sampleData().misafirhaneler[1];
      expect(
        BudgetTripPlanner.maskedFacilityName(facility),
        '•••••• Öğretmenevi',
      );
    });
  });

  group('BudgetTripWizardScreen & BudgetTripHomeCard', () {
    testWidgets('ücretsiz modda 1. paketi açık, 2+ paketleri Pro kilitli gösterir', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      Misafirhane? openedFacility;
      var proOpens = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (m) => openedFacility = m,
            onOpenPro: () => proOpens++,
            overrideProForTest: false,
          ),
        ),
      );
      await tester.pump();

      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;

      // Varsayılan sorgu: Ankara, 2 gece, 2 kişi, 5.000 TL, Kamu, Araçla.
      // Paket #1 ücretsiz açılmalı ve 'Tesisi İncele' butonu çalışmalı.
      final inspectBtn = find.text('Tesisi İncele');
      await tester.scrollUntilVisible(
        inspectBtn,
        250,
        scrollable: listScroll,
      );
      await tester.ensureVisible(inspectBtn);
      await tester.pump();
      expect(find.textContaining('BÜTÇENE TAM UYGUN #1'), findsOneWidget);
      await tester.tap(inspectBtn);
      await tester.pump();
      expect(openedFacility, isNotNull);

      // Diğer şehirler Pro kilitli kartta gösterilmeli ve Pro CTA tıklanabilmeli.
      final proCta = find.text('Tüm Bütçe Rotalarını Aç (Pro)');
      await tester.scrollUntilVisible(proCta, 250, scrollable: listScroll);
      await tester.ensureVisible(proCta);
      await tester.pump();
      expect(proCta, findsOneWidget);
      await tester.tap(proCta);
      await tester.pump();
      expect(proOpens, 1);
    });

    testWidgets('Pro modda tüm paketler kilitsiz açılır', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (_) {},
            onOpenPro: () {},
            overrideProForTest: true,
          ),
        ),
      );
      await tester.pump();

      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final rank2Finder = find.textContaining('#2 ·');
      await tester.scrollUntilVisible(
        rank2Finder,
        250,
        scrollable: listScroll,
      );
      expect(find.text('Tüm Bütçe Rotalarını Aç (Pro)'), findsNothing);
      expect(rank2Finder, findsOneWidget);
    });

    testWidgets('düşük bütçede tek dokunuşla bütçe yükseltme önerisi çalışır', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      // Tüm tesisleri yüksek fiyatlı yap ki varsayılan 5.000 TL boş dönsün.
      FacilityPriceRepository.instance.applyJsonString(
        jsonEncode({
          'tesisler': [
            {
              'il': 'Eskişehir',
              'isim': 'Eskişehir Öğretmenevi',
              'fiyat_kamu_personeli': '1500 TL',
              'fiyat_sivil': '1800 TL',
            },
          ],
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (_) {},
            onOpenPro: () {},
            overrideProForTest: false,
          ),
        ),
      );
      await tester.pump();

      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final raiseFinder = find.textContaining('Bütçeyi');
      await tester.scrollUntilVisible(
        raiseFinder.last,
        250,
        scrollable: listScroll,
      );
      await tester.ensureVisible(raiseFinder.last);
      await tester.pump();
      expect(
        find.textContaining('bütçe içinde paket bulunamadı'),
        findsOneWidget,
      );

      await tester.tap(raiseFinder.last);
      await tester.pump();
      expect(find.textContaining('BÜTÇENE TAM UYGUN #1'), findsOneWidget);
    });

    testWidgets('320px dar karanlık ekranda 1.6x metin ölçeğinde taşma olmaz', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkDarkTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (_) {},
            onOpenPro: () {},
            overrideProForTest: false,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('BudgetTripHomeCard tıklama aksiyonunu tetikler', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: BudgetTripHomeCard(onTap: () => tapped++),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(BudgetTripHomeCard));
      await tester.pump();
      expect(tapped, 1);
      expect(find.text('Bütçeme Göre Tatil'), findsOneWidget);
    });

    testWidgets('yakıt türü seçici alt penceresi LPG seçip maliyeti günceller', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (_) {},
            onOpenPro: () {},
            overrideProForTest: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Benzin ·'), findsOneWidget);
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();

      expect(find.text('Araç Yakıt & Tüketim Ayarı'), findsOneWidget);
      await tester.tap(find.textContaining('LPG ('));
      await tester.pump();
      await tester.tap(find.text('Uygula'));
      await tester.pumpAndSettle();

      expect(FuelPriceRepository.instance.userSettings.value.fuelType, FuelType.lpg);
      expect(find.textContaining('LPG ·'), findsOneWidget);
    });

    testWidgets('+N tesis daha gör tıklanınca o ildeki diğer tesisleri açar', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      BudgetTripWizardSession.budgetTl = 7500;
      Misafirhane? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (m) => opened = m,
            onOpenPro: () {},
            overrideProForTest: true,
          ),
        ),
      );
      await tester.pump();

      final listScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final moreFinder = find.text('+1 tesis daha gör');
      await tester.scrollUntilVisible(
        moreFinder,
        250,
        scrollable: listScroll,
      );
      await tester.ensureVisible(moreFinder);
      await tester.pump();

      await tester.tap(moreFinder);
      await tester.pumpAndSettle();

      expect(find.text('Eskişehir Polisevi'), findsOneWidget);
      await tester.tap(find.text('Eskişehir Polisevi'));
      await tester.pumpAndSettle();
      expect(opened?.isim, 'Eskişehir Polisevi');
    });

    testWidgets('Kamu seçiliyken Kurumum seçicisi görünür, Sivilde gizlenir', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          home: BudgetTripWizardScreen(
            repository: _StubRepository(_sampleData()),
            onOpenFacility: (_) {},
            onOpenPro: () {},
            overrideProForTest: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Kurumum:'), findsOneWidget);
      await tester.tap(find.text('Seç'));
      await tester.pumpAndSettle();

      expect(find.text('Kurumumu Seç'), findsOneWidget);
      await tester.tap(find.text('MEB / Öğretmen'));
      await tester.pumpAndSettle();

      expect(find.text('Kurumum: MEB / Öğretmen'), findsOneWidget);
      expect(find.text('Kurum tarifesi'), findsWidgets);

      // Sivil seçilince Kurumum satırı gizlenmeli.
      await tester.tap(find.text('Sivil'));
      await tester.pump();
      expect(find.textContaining('Kurumum:'), findsNothing);
    });
  });

  group('PublicInstitution kurum tarifesi eşleştirmesi', () {
    test('MEB seçilince yalnızca öğretmenevinde kurum fiyatı, polisevinde kamu fiyatı uygulanır', () {
      final result = BudgetTripPlanner.buildPlan(
        query: const BudgetTripQuery(
          departureProvince: 'Ankara',
          nights: 2,
          adults: 2,
          totalBudgetTl: 5000,
          profile: BestValueBasis.kamu,
          institution: PublicInstitution.meb,
          transport: BudgetTransportMode.lodgingOnly,
        ),
        data: _sampleData(),
        activeGuides: const [],
        camps: const [],
      );

      final eski = result.packages.firstWhere((p) => p.province == 'Eskişehir');
      // Eskişehir Öğretmenevi: 380 TL (kurum) * 2 * 2 = 1520 TL
      expect(eski.perPersonNightPrice, 380);
      expect(eski.stayCost, 1520);
      expect(eski.usedInstitutionTariff, isTrue);

      // Aynı ildeki Eskişehir Polisevi öğretmene kendi kurum fiyatını (420) vermez; kamu fiyatından (650) hesaplar!
      final polisevi = eski.otherFacilities.single;
      expect(polisevi.perPersonNightPrice, 650);
      expect(polisevi.usedInstitutionTariff, isFalse);

      // Orduevi MEB personeline kapalı kalmaya devam eder.
      expect(result.packages.any((p) => p.province == 'Karabük'), isFalse);
    });

    test('TSK seçilince orduevi açılır ve kurum tarifesi uygulanır', () {
      final result = BudgetTripPlanner.buildPlan(
        query: const BudgetTripQuery(
          departureProvince: 'Ankara',
          nights: 2,
          adults: 2,
          totalBudgetTl: 5000,
          profile: BestValueBasis.kamu,
          institution: PublicInstitution.tsk,
          transport: BudgetTransportMode.lodgingOnly,
        ),
        data: _sampleData(),
        activeGuides: const [],
        camps: const [],
      );

      final karabuk = result.packages.firstWhere((p) => p.province == 'Karabük');
      expect(karabuk.facility.isim, 'Safranbolu Orduevi');
      expect(karabuk.perPersonNightPrice, 350);
      expect(karabuk.usedInstitutionTariff, isTrue);
    });
  });

  group('FuelPriceRepository', () {
    test('JSON pompa fiyatlarını doğrular, bozuk veriyi reddeder ve TL/km hesaplar', () {
      final repo = FuelPriceRepository.instance;
      expect(
        repo.applyJsonString(
          '{"guncelleme":"2026-12-14","kaynak":"Opet","benzin":80.0,"motorin":90.0,"lpg":50.0,"elektrik_kwh":12.0}',
        ),
        isTrue,
      );
      expect(repo.prices.value.benzin, 80.0);
      // Varsayılan Benzin 7.0 L/100km * 80 TL/L = 5.60 TL/km
      expect(repo.effectiveTlPerKm(), closeTo(5.60, 0.001));

      // Sınır dışı bozuk JSON mevcut sağlıklı değeri bozmamalı.
      expect(
        repo.applyJsonString('{"benzin":9999,"motorin":0,"lpg":-5}'),
        isFalse,
      );
      expect(repo.prices.value.benzin, 80.0);
    });
  });
}
