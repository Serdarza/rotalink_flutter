import 'dart:math' as math;

import '../constants/facility_stay_rules.dart';
import '../data/facility_price_repository.dart';
import '../data/facility_reservation_repository.dart';
import '../data/firebase_rota_repository.dart';
import '../data/fuel_price_repository.dart';
import '../data/guide_repository.dart';
import '../data/kamp_repository.dart';
import '../models/gezi_yemek_item.dart';
import '../models/guide_item.dart';
import '../models/misafirhane.dart';
import '../utils/best_value_facility.dart';
import '../utils/geo_helpers.dart';
import '../utils/minimum_price_amount.dart';
import '../utils/safe_map_coordinates.dart';
import '../utils/search_normalize.dart';

enum BudgetTransportMode { car, lodgingOnly }

/// Kamu personeli kullanıcının kendi kurumu.
///
/// Yalnızca eşleşen kurum tesislerinde `Kurum Personeli` tarifesi (ve kuruma
/// özel konaklama hakkı) uygulanır; diğer tüm tesislerde `Kamu` tarifesi
/// kullanılmaya devam eder.
enum PublicInstitution {
  genelKamu('Genel Kamu (Tüm kurumlar)', 'Genel Kamu', []),
  meb('MEB / Öğretmen', 'MEB / Öğretmen', ['ogretmen', 'meb', 'uygulamaotel']),
  emniyet('Emniyet / Polis', 'Emniyet', ['polis', 'emniyet']),
  tsk('TSK / Jandarma / MSB', 'TSK / Jandarma', [
    'ordu',
    'jandarma',
    'msb',
    'askeri',
    'sahilguvenlik',
  ]),
  adalet('Adalet Bakanlığı / Yargı', 'Adalet / Yargı', [
    'hakim',
    'adalet',
    'adliye',
    'sayistay',
  ]),
  saglik('Sağlık Bakanlığı', 'Sağlık', ['saglik', 'hekim', 'hastane']),
  universite('Üniversite / Akademik', 'Üniversite', ['universite']),
  dsi('DSİ (Devlet Su İşleri)', 'DSİ', ['dsi', 'devletsu']),
  karayollari('Karayolları (KGM)', 'Karayolları', ['karayol', 'kgm']),
  orman('Orman (OGM)', 'Orman', ['orman', 'ogm']),
  maliye('Hazine ve Maliye', 'Maliye', [
    'maliye',
    'defterdar',
    'vergi',
    'gib',
  ]),
  cevre('Çevre, Şehircilik ve İklim', 'Çevre & Şehircilik', [
    'cevre',
    'sehircilik',
    'tapu',
    'tkgm',
  ]),
  enerji('Enerji (TEİAŞ / TEDAŞ / EÜAŞ)', 'Enerji', [
    'teias',
    'tedas',
    'euas',
    'botas',
    'tpao',
  ]),
  dhmi('DHMİ (Havalimanları)', 'DHMİ', ['dhmi', 'havaliman']),
  tcdd('TCDD (Demiryolları)', 'TCDD', ['tcdd', 'demiryol']),
  ptt('PTT', 'PTT', ['ptt']),
  diyanet('Diyanet İşleri', 'Diyanet', ['diyanet', 'muftuluk']),
  belediye('Belediye / İl Özel İdaresi', 'Belediye', [
    'belediye',
    'ozelidare',
  ]),
  tarimMeteoroloji('Tarım & Meteoroloji', 'Tarım & Meteoroloji', [
    'meteoroloji',
    'tarim',
    'tigem',
    'tmo',
  ]);

  const PublicInstitution(this.label, this.shortLabel, this.keywords);

  final String label;
  final String shortLabel;
  final List<String> keywords;

  String get id => name;

  bool matchesFacility(Misafirhane m) {
    if (this == PublicInstitution.genelKamu || keywords.isEmpty) return false;
    final tip = normalizeForSearch(m.tip);
    final isim = normalizeForSearch(m.isim);
    for (final kw in keywords) {
      if (tip.contains(kw) || isim.contains(kw)) return true;
    }
    return false;
  }

  static PublicInstitution fromId(String? raw) {
    for (final v in PublicInstitution.values) {
      if (v.name == raw) return v;
    }
    return PublicInstitution.genelKamu;
  }
}

class BudgetTripQuery {
  const BudgetTripQuery({
    required this.departureProvince,
    required this.nights,
    required this.adults,
    required this.totalBudgetTl,
    required this.profile,
    this.institution = PublicInstitution.genelKamu,
    this.transport = BudgetTransportMode.car,
    this.fuelTlPerKm,
  });

  final String departureProvince;
  final int nights;
  final int adults;
  final double totalBudgetTl;
  final BestValueBasis profile;
  final PublicInstitution institution;
  final BudgetTransportMode transport;

  /// Belirtilmezse [FuelPriceRepository.instance.effectiveTlPerKm] kullanılır.
  final double? fuelTlPerKm;
}

/// Aynı ilde bütçeye uyan her bir tesis seçeneği.
class BudgetFacilityOption {
  const BudgetFacilityOption({
    required this.facility,
    required this.perPersonNightPrice,
    required this.stayCost,
    required this.oneWayRoadKm,
    required this.roundTripFuelCost,
    required this.estimatedTotal,
    required this.hasReservationChannel,
    required this.isConfirmedPrice,
    this.usedInstitutionTariff = false,
  });

  final Misafirhane facility;
  final double perPersonNightPrice;
  final double stayCost;
  final int? oneWayRoadKm;
  final double roundTripFuelCost;
  final double estimatedTotal;
  final bool hasReservationChannel;
  final bool isConfirmedPrice;
  final bool usedInstitutionTariff;
}

class BudgetTripPackage {
  const BudgetTripPackage({
    required this.province,
    required this.facility,
    required this.perPersonNightPrice,
    required this.stayCost,
    required this.oneWayRoadKm,
    required this.roundTripFuelCost,
    required this.estimatedTotal,
    required this.remainingBudget,
    this.otherFacilities = const [],
    required this.geziHighlights,
    required this.yemekHighlights,
    required this.relatedGuides,
    required this.campCount,
    required this.hasReservationChannel,
    required this.isConfirmedPrice,
    this.usedInstitutionTariff = false,
  });

  final String province;
  final Misafirhane facility;
  final double perPersonNightPrice;
  final double stayCost;
  final int? oneWayRoadKm;
  final double roundTripFuelCost;
  final double estimatedTotal;
  final double remainingBudget;
  final List<BudgetFacilityOption> otherFacilities;
  int get otherFacilitiesInProvince => otherFacilities.length;
  final List<String> geziHighlights;
  final List<String> yemekHighlights;
  final List<GuideItem> relatedGuides;
  final int campCount;
  final bool hasReservationChannel;
  final bool isConfirmedPrice;
  final bool usedInstitutionTariff;
}

class BudgetTripPlanResult {
  const BudgetTripPlanResult({
    required this.packages,
    required this.totalMatchingFacilities,
    this.cheapestOverBudgetTotal,
  });

  final List<BudgetTripPackage> packages;
  final int totalMatchingFacilities;
  final double? cheapestOverBudgetTotal;
}

/// Gerçek tesis fiyatları, konaklama kuralları, koordinat mesafesi, gezi/yemek
/// listeleri ve ücretsiz rehber verileriyle bütçeye uygun tatil paketleri üretir.
abstract final class BudgetTripPlanner {
  /// Ortalama karayolu çarpanı (kuş uçuşu -> karayolu).
  static const double roadDetourFactor = 1.22;

  /// Güncel yakıt türü/tüketimine göre varsayılan tahmini yakıt maliyeti (TL / km).
  static double get estimatedFuelTlPerKm =>
      FuelPriceRepository.instance.effectiveTlPerKm();

  static BudgetTripPlanResult buildPlan({
    required BudgetTripQuery query,
    required RotaDataState? data,
    FacilityPriceRepository? priceRepository,
    FacilityReservationRepository? reservationRepository,
    List<GuideItem>? activeGuides,
    List<KampAlani>? camps,
  }) {
    final facilities = _allFacilities(data);
    if (facilities.isEmpty) {
      return const BudgetTripPlanResult(
        packages: [],
        totalMatchingFacilities: 0,
      );
    }

    final priceRepo = priceRepository ?? FacilityPriceRepository.instance;
    final rezRepo =
        reservationRepository ?? FacilityReservationRepository.instance;
    final guides = activeGuides ?? GuideRepository.instance.activeGuides();
    final campItems = camps ?? KampRepository.instance.items.value;

    final depNorm = normalizeForSearch(query.departureProvince);
    final depPoint = _provinceCentroid(facilities, depNorm);

    // Gezi, yemek, rehber ve kamp verilerini il anahtarına göre tek geçişte grupla.
    final geziByIl = <String, List<String>>{};
    for (final g in data?.gezi ?? const <GeziYemekItem>[]) {
      final k = normalizeForSearch(g.il);
      final name = g.isim.trim();
      if (k.isEmpty || name.isEmpty) continue;
      final list = geziByIl.putIfAbsent(k, () => <String>[]);
      if (list.length < 3 && !list.contains(name)) list.add(name);
    }

    final yemekByIl = <String, List<String>>{};
    for (final y in data?.yemek ?? const <GeziYemekItem>[]) {
      final k = normalizeForSearch(y.il);
      final name = y.isim.trim();
      if (k.isEmpty || name.isEmpty) continue;
      final list = yemekByIl.putIfAbsent(k, () => <String>[]);
      if (list.length < 2 && !list.contains(name)) list.add(name);
    }

    final guidesByIl = <String, List<GuideItem>>{};
    for (final guide in guides) {
      for (final il in guide.bagliIller) {
        final k = normalizeForSearch(il);
        if (k.isEmpty) continue;
        final list = guidesByIl.putIfAbsent(k, () => <GuideItem>[]);
        if (list.length < 2 && !list.any((e) => e.id == guide.id)) {
          list.add(guide);
        }
      }
    }

    final campCountByIl = <String, int>{};
    for (final camp in campItems) {
      final k = normalizeForSearch(camp.il);
      if (k.isEmpty) continue;
      campCountByIl[k] = (campCountByIl[k] ?? 0) + 1;
    }

    // Her tesis için gerçek fiyat ve toplam maliyeti hesapla.
    final candidatesByIl = <String, List<_ScoredCandidate>>{};
    var totalMatching = 0;
    double? cheapestOverBudget;

    for (final raw in facilities) {
      final ilNorm = normalizeForSearch(raw.il);
      if (ilNorm.isEmpty) continue;
      if (depNorm.isNotEmpty && ilNorm == depNorm) continue;

      final ownsFacility =
          query.profile == BestValueBasis.kamu &&
          query.institution.matchesFacility(raw);

      if (!_isEligibleForProfile(raw, query.profile, ownsFacility: ownsFacility)) {
        continue;
      }

      final priceInfo = _resolveNightPrice(
        raw,
        query.profile,
        priceRepo,
        ownsFacility: ownsFacility,
      );
      if (priceInfo == null || priceInfo.amount <= 0) continue;

      final stayCost = priceInfo.amount * query.adults * query.nights;

      int? oneWayKm;
      double fuelCost = 0;
      if (depPoint != null && _hasValidPoint(raw)) {
        final straightKm =
            distanceMetersFast(
              depPoint.$1,
              depPoint.$2,
              raw.latitude,
              raw.longitude,
            ) /
            1000.0;
        if (straightKm.isFinite && straightKm > 0) {
          oneWayKm = math.max(15, (straightKm * roadDetourFactor).round());
          if (query.transport == BudgetTransportMode.car) {
            final tlPerKm =
                (query.fuelTlPerKm != null && query.fuelTlPerKm! > 0)
                ? query.fuelTlPerKm!
                : FuelPriceRepository.instance.effectiveTlPerKm();
            final rawFuel = oneWayKm * 2 * tlPerKm;
            fuelCost = (rawFuel / 50).round() * 50.0;
          }
        }
      }

      // Araçlı modda koordinatı bilinmeyen tesisi yanlış 0 TL yakıtla öne alma.
      if (query.transport == BudgetTransportMode.car &&
          depPoint != null &&
          oneWayKm == null) {
        continue;
      }

      final total = stayCost + fuelCost;
      if (total > query.totalBudgetTl) {
        if (cheapestOverBudget == null || total < cheapestOverBudget) {
          cheapestOverBudget = total;
        }
        continue;
      }

      totalMatching++;
      final resolvedRez = rezRepo.resolveFacility(raw);
      final hasRez =
          resolvedRez.hasOnlineReservation ||
          resolvedRez.hasContactEmail ||
          resolvedRez.hasWhatsAppReservation;

      candidatesByIl
          .putIfAbsent(ilNorm, () => <_ScoredCandidate>[])
          .add(
            _ScoredCandidate(
              facility: resolvedRez,
              perPersonNightPrice: priceInfo.amount,
              isConfirmedPrice: priceInfo.confirmed,
              usedInstitutionTariff: priceInfo.usedInstitutionTariff,
              stayCost: stayCost,
              oneWayRoadKm: oneWayKm,
              roundTripFuelCost: fuelCost,
              estimatedTotal: total,
              hasReservationChannel: hasRez,
            ),
          );
    }

    // Her ilden en iyi tesisi seç ve il paketlerini oluştur.
    final packages = <BudgetTripPackage>[];
    for (final entry in candidatesByIl.entries) {
      final ilNorm = entry.key;
      final list = entry.value;
      list.sort((a, b) {
        // Öncelik: doğrulanmış fiyat + rezervasyon kanalı olan + en düşük toplam maliyet.
        final aScore =
            a.estimatedTotal -
            (a.hasReservationChannel ? 180 : 0) -
            (a.isConfirmedPrice ? 120 : 0);
        final bScore =
            b.estimatedTotal -
            (b.hasReservationChannel ? 180 : 0) -
            (b.isConfirmedPrice ? 120 : 0);
        return aScore.compareTo(bScore);
      });

      final best = list.first;
      final others = list
          .skip(1)
          .map(
            (c) => BudgetFacilityOption(
              facility: c.facility,
              perPersonNightPrice: c.perPersonNightPrice,
              stayCost: c.stayCost,
              oneWayRoadKm: c.oneWayRoadKm,
              roundTripFuelCost: c.roundTripFuelCost,
              estimatedTotal: c.estimatedTotal,
              hasReservationChannel: c.hasReservationChannel,
              isConfirmedPrice: c.isConfirmedPrice,
              usedInstitutionTariff: c.usedInstitutionTariff,
            ),
          )
          .toList(growable: false);
      packages.add(
        BudgetTripPackage(
          province: best.facility.il.trim(),
          facility: best.facility,
          perPersonNightPrice: best.perPersonNightPrice,
          stayCost: best.stayCost,
          oneWayRoadKm: best.oneWayRoadKm,
          roundTripFuelCost: best.roundTripFuelCost,
          estimatedTotal: best.estimatedTotal,
          remainingBudget: math.max(0, query.totalBudgetTl - best.estimatedTotal),
          otherFacilities: List<BudgetFacilityOption>.unmodifiable(others),
          geziHighlights: List<String>.unmodifiable(
            geziByIl[ilNorm] ?? const [],
          ),
          yemekHighlights: List<String>.unmodifiable(
            yemekByIl[ilNorm] ?? const [],
          ),
          relatedGuides: List<GuideItem>.unmodifiable(
            guidesByIl[ilNorm] ?? const [],
          ),
          campCount: campCountByIl[ilNorm] ?? 0,
          hasReservationChannel: best.hasReservationChannel,
          isConfirmedPrice: best.isConfirmedPrice,
          usedInstitutionTariff: best.usedInstitutionTariff,
        ),
      );
    }

    // Paket sıralaması: hafta sonu/kısa kaçamaklarda makul mesafe + zengin içerik + ekonomik toplam.
    packages.sort((a, b) {
      final scoreA = _packageRankScore(a, query);
      final scoreB = _packageRankScore(b, query);
      final cmp = scoreA.compareTo(scoreB);
      if (cmp != 0) return cmp;
      return a.estimatedTotal.compareTo(b.estimatedTotal);
    });

    return BudgetTripPlanResult(
      packages: List<BudgetTripPackage>.unmodifiable(packages),
      totalMatchingFacilities: totalMatching,
      cheapestOverBudgetTotal: cheapestOverBudget,
    );
  }

  static double _packageRankScore(BudgetTripPackage pkg, BudgetTripQuery q) {
    var score = pkg.estimatedTotal;
    final km = pkg.oneWayRoadKm;
    if (km != null && q.transport == BudgetTransportMode.car) {
      // Kısa kaçamaklarda (1-2 gece) 550 km üstü sürüşleri alta iter.
      final comfortableMaxKm = q.nights <= 2 ? 520 : 850;
      if (km > comfortableMaxKm) {
        score += (km - comfortableMaxKm) * 4.5;
      } else if (km >= 90 && km <= 420) {
        score -= 220;
      }
    }
    if (pkg.hasReservationChannel) score -= 240;
    if (pkg.geziHighlights.isNotEmpty) score -= 140;
    if (pkg.relatedGuides.isNotEmpty) score -= 120;
    if (pkg.otherFacilitiesInProvince > 0) score -= 90;
    return score;
  }

  static List<Misafirhane> _allFacilities(RotaDataState? data) {
    if (data == null) return const [];
    return data.aramaIcinTumTesisler.isNotEmpty
        ? data.aramaIcinTumTesisler
        : data.misafirhaneler;
  }

  static bool _isEligibleForProfile(
    Misafirhane m,
    BestValueBasis profile, {
    bool ownsFacility = false,
  }) {
    final rule = FacilityStayRules.forFacility(m);
    if (profile == BestValueBasis.sivil) {
      return rule.civilAccess != StayAccess.notAllowed;
    }
    if (ownsFacility) {
      return rule.institutionAccess != StayAccess.notAllowed;
    }
    return rule.publicAccess != StayAccess.notAllowed;
  }

  static ({double amount, bool confirmed, bool usedInstitutionTariff})?
  _resolveNightPrice(
    Misafirhane m,
    BestValueBasis profile,
    FacilityPriceRepository priceRepo, {
    bool ownsFacility = false,
  }) {
    final entry = priceRepo.lookup(m.il, m.isim);
    if (entry == null) return null;

    ({double amount, bool confirmed})? standardPrice() {
      if (entry.tarife != null) {
        final structured = singleNightPriceFor(m, profile);
        if (structured != null && structured.amount > 0) {
          return (amount: structured.amount, confirmed: structured.confirmed);
        }
      }
      final rawLegacy = profile == BestValueBasis.sivil
          ? entry.fiyatSivil
          : (entry.fiyatKamuPersoneli ?? entry.fiyatSivil);
      if (rawLegacy == null || rawLegacy.trim().isEmpty) return null;
      final parsed = minimumPriceAmount(rawLegacy);
      if (parsed == null || parsed <= 0) return null;
      return (
        amount: parsed,
        confirmed: entry.tarife?.dogrulama?.isConfirmed ?? false,
      );
    }

    ({double amount, bool confirmed})? kurumPrice() {
      if (entry.tarife != null) {
        final structured = singleNightKurumPriceFor(m);
        if (structured != null && structured.amount > 0) {
          return (amount: structured.amount, confirmed: structured.confirmed);
        }
      }
      final rawKurum = entry.fiyatKurumPersoneli;
      if (rawKurum == null || rawKurum.trim().isEmpty) return null;
      final parsed = minimumPriceAmount(rawKurum);
      if (parsed == null || parsed <= 0) return null;
      return (
        amount: parsed,
        confirmed: entry.tarife?.dogrulama?.isConfirmed ?? false,
      );
    }

    final std = standardPrice();
    if (ownsFacility) {
      final krm = kurumPrice();
      if (krm != null && (std == null || krm.amount <= std.amount)) {
        return (
          amount: krm.amount,
          confirmed: krm.confirmed,
          usedInstitutionTariff: true,
        );
      }
    }
    if (std == null) return null;
    return (
      amount: std.amount,
      confirmed: std.confirmed,
      usedInstitutionTariff: false,
    );
  }

  static bool _hasValidPoint(Misafirhane m) =>
      m.latitude != 0 &&
      m.longitude != 0 &&
      isValidWgs84LatLng(m.latitude, m.longitude);

  static (double, double)? _provinceCentroid(
    List<Misafirhane> facilities,
    String ilNorm,
  ) {
    if (ilNorm.isEmpty) return null;
    var sumLat = 0.0;
    var sumLon = 0.0;
    var count = 0;
    for (final m in facilities) {
      if (normalizeForSearch(m.il) != ilNorm) continue;
      if (!_hasValidPoint(m)) continue;
      sumLat += m.latitude;
      sumLon += m.longitude;
      count++;
    }
    if (count == 0) return null;
    return (sumLat / count, sumLon / count);
  }

  /// Paylaşım ve maskeleme için tesis adını kilitli önizlemede maskeler.
  static String maskedFacilityName(Misafirhane m) {
    final tip = m.tip.trim();
    if (tip.isNotEmpty) return '•••••• $tip';
    return '•••••• Kamu Tesisi';
  }
}

class _ScoredCandidate {
  const _ScoredCandidate({
    required this.facility,
    required this.perPersonNightPrice,
    required this.isConfirmedPrice,
    required this.usedInstitutionTariff,
    required this.stayCost,
    required this.oneWayRoadKm,
    required this.roundTripFuelCost,
    required this.estimatedTotal,
    required this.hasReservationChannel,
  });

  final Misafirhane facility;
  final double perPersonNightPrice;
  final bool isConfirmedPrice;
  final bool usedInstitutionTariff;
  final double stayCost;
  final int? oneWayRoadKm;
  final double roundTripFuelCost;
  final double estimatedTotal;
  final bool hasReservationChannel;
}
