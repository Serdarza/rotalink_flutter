import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../billing/premium_account_bridge.dart';
import '../billing/premium_presentation.dart';
import '../billing/price_access.dart';
import '../billing/pro_service.dart';
import '../constants/store_links.dart';
import '../data/facility_price_repository.dart';
import '../data/facility_reservation_repository.dart';
import '../data/firebase_rota_repository.dart';
import '../data/fuel_price_repository.dart';
import '../data/guide_repository.dart';
import '../data/kamp_repository.dart';
import '../models/guide_item.dart';
import '../models/misafirhane.dart';
import '../navigation/rotalink_shell_scope.dart';
import '../services/budget_trip_planner.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../theme/system_ui.dart';
import '../utils/best_value_facility.dart';
import '../utils/main_map_search.dart';
import '../utils/search_normalize.dart';
import '../widgets/facility_tariff_view.dart' show formatTl;

/// "Bütçemi Söyle, Tatilimi Çiz" — gerçek misafirhane fiyatları, mesafe bazlı
/// tahmini yakıt ve ücretsiz gezi/rehber verileriyle bütçeye uygun hazır tatil
/// paketleri üreten sihirbaz ekranı.
class BudgetTripWizardScreen extends StatefulWidget {
  const BudgetTripWizardScreen({
    super.key,
    required this.repository,
    required this.onOpenFacility,
    required this.onOpenPro,
    this.onBack,
    this.onOpenGuide,
    this.overrideProForTest,
  });

  final FirebaseRotaRepository repository;
  final ValueChanged<Misafirhane> onOpenFacility;
  final VoidCallback onOpenPro;
  final VoidCallback? onBack;
  final ValueChanged<GuideItem>? onOpenGuide;
  final bool? overrideProForTest;

  @override
  State<BudgetTripWizardScreen> createState() => _BudgetTripWizardScreenState();
}

/// Kullanıcının sihirbazdaki son seçimlerini oturum boyunca saklar;
/// tesis detayından Geri ile dönünce seçimler sıfırlanmaz.
class BudgetTripWizardSession {
  static String departure = 'Ankara';
  static int nights = 2;
  static int adults = 2;
  static double budgetTl = 5000;
  static BestValueBasis profile = BestValueBasis.kamu;
  static PublicInstitution institution = PublicInstitution.genelKamu;
  static BudgetTransportMode transport = BudgetTransportMode.car;

  static void reset() {
    departure = 'Ankara';
    nights = 2;
    adults = 2;
    budgetTl = 5000;
    profile = BestValueBasis.kamu;
    institution = PublicInstitution.genelKamu;
    transport = BudgetTransportMode.car;
  }
}

class _BudgetTripWizardScreenState extends State<BudgetTripWizardScreen> {
  static const _quickDepartures = ['Ankara', 'İstanbul', 'İzmir', 'Bursa'];
  static const _budgetPresets = [3500.0, 5000.0, 7500.0, 10000.0, 15000.0];
  static const double _minBudget = 2000;
  static const double _maxBudget = 25000;

  late final Stream<RotaDataState> _dataStream;

  String get _departure => BudgetTripWizardSession.departure;
  set _departure(String v) => BudgetTripWizardSession.departure = v;

  int get _nights => BudgetTripWizardSession.nights;
  set _nights(int v) => BudgetTripWizardSession.nights = v;

  int get _adults => BudgetTripWizardSession.adults;
  set _adults(int v) => BudgetTripWizardSession.adults = v;

  double get _budgetTl => BudgetTripWizardSession.budgetTl;
  set _budgetTl(double v) => BudgetTripWizardSession.budgetTl = v;

  BestValueBasis get _profile => BudgetTripWizardSession.profile;
  set _profile(BestValueBasis v) => BudgetTripWizardSession.profile = v;

  PublicInstitution get _institution => BudgetTripWizardSession.institution;
  set _institution(PublicInstitution v) =>
      BudgetTripWizardSession.institution = v;

  BudgetTransportMode get _transport => BudgetTripWizardSession.transport;
  set _transport(BudgetTransportMode v) =>
      BudgetTripWizardSession.transport = v;

  static const _prefInstitutionKey = 'rotalink_budget_institution_v1';

  @override
  void initState() {
    super.initState();
    _dataStream = widget.repository.watchRoot();
    if (!FacilityPriceRepository.instance.isReady) {
      unawaited(FacilityPriceRepository.instance.ensureLocalDataReady());
    }
    unawaited(FacilityReservationRepository.instance.ensureLocalDataReady());
    unawaited(GuideRepository.instance.ensureLocalDataReady());
    unawaited(KampRepository.instance.ensureLoaded());
    unawaited(FuelPriceRepository.instance.ensureLoaded());
    unawaited(_loadSavedInstitution());
  }

  Future<void> _loadSavedInstitution() async {
    if (_institution != PublicInstitution.genelKamu) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefInstitutionKey);
      if (saved == null || !mounted) return;
      final parsed = PublicInstitution.fromId(saved);
      if (parsed != _institution) {
        setState(() => _institution = parsed);
      }
    } catch (_) {}
  }

  Future<void> _pickInstitution() async {
    final picked = await showModalBottomSheet<PublicInstitution>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _InstitutionPickerSheet(selected: _institution),
    );
    if (picked == null || !mounted) return;
    setState(() => _institution = picked);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefInstitutionKey, picked.id);
    } catch (_) {}
  }

  Future<void> _openFuelSettings() async {
    final repo = FuelPriceRepository.instance;
    final next = await showModalBottomSheet<FuelUserSettings>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FuelSettingsSheet(
        prices: repo.prices.value,
        initial: repo.userSettings.value,
      ),
    );
    if (next != null) {
      await repo.updateUserSettings(next);
    }
  }

  Future<void> _openProvinceFacilities(BudgetTripPackage pkg) async {
    final picked = await showModalBottomSheet<Misafirhane>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProvinceFacilitiesSheet(
        package: pkg,
        nights: _nights,
        adults: _adults,
        transport: _transport,
      ),
    );
    if (picked != null && mounted) {
      widget.onOpenFacility(picked);
    }
  }

  bool get _isProUnlocked {
    if (widget.overrideProForTest != null) return widget.overrideProForTest!;
    if (PriceAccess.unlocked) return true;
    final account = ServerPremiumAccountBridge.instance.account;
    if (account?.plan == null) return false;
    return account!.status == PremiumSubscriptionStatus.active ||
        account.status == PremiumSubscriptionStatus.renewalOff;
  }

  Future<void> _pickDepartureProvince(List<String> provinces) async {
    if (provinces.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProvincePickerSheet(
        provinces: provinces,
        selected: _departure,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _departure = picked);
    }
  }

  Future<void> _sharePackage(BudgetTripPackage pkg) async {
    final lines = <String>[
      '📍 $_departure çıkışlı · ${pkg.province} (${pkg.facility.isim.trim()})',
      '🛏️ $_adults kişi × $_nights gece konaklama: ${formatTl(pkg.stayCost)}',
      if (_transport == BudgetTransportMode.car && pkg.oneWayRoadKm != null)
        '⛽ Tahmini gidiş-dönüş yakıt (~${pkg.oneWayRoadKm! * 2} km): ~${formatTl(pkg.roundTripFuelCost)}',
      '✅ Tahmini toplam: ~${formatTl(pkg.estimatedTotal)} (${formatTl(_budgetTl)} bütçe içinde)',
      if (pkg.geziHighlights.isNotEmpty)
        '🗺️ Gezilecek yerler: ${pkg.geziHighlights.join(", ")}',
    ];
    final msg = StoreLinks.shareMessage(
      'Rotalink ile ${formatTl(_budgetTl)} bütçeye $_nights gecelik ${pkg.province} tatili buldum!',
      lines,
    );
    await Share.share(msg, subject: '${pkg.province} Bütçeli Tatil Planı');
  }

  @override
  Widget build(BuildContext context) {
    final listenable = Listenable.merge([
      FacilityPriceRepository.instance.updates,
      FacilityReservationRepository.instance.revision,
      GuideRepository.instance.revision,
      KampRepository.instance.items,
      FuelPriceRepository.instance.prices,
      FuelPriceRepository.instance.userSettings,
      ProService.instance.isPro,
      ServerPremiumAccountBridge.instance,
    ]);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: RotalinkSystemUi.forBrightness(Theme.of(context).brightness),
      child: Scaffold(
        backgroundColor: AraUi.pageOf(context),
        appBar: AppBar(
          leading: widget.onBack != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Geri',
                  onPressed: widget.onBack,
                )
              : null,
          title: const Text('Bütçeme Göre Tatil Çiz'),
          backgroundColor: AppColors.surfaceOf(context),
          foregroundColor: AppColors.textStrongOf(context),
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: StreamBuilder<RotaDataState>(
            stream: _dataStream,
            initialData: widget.repository.currentState,
            builder: (context, snapshot) {
              final data = snapshot.data;
              final provinces = data == null
                  ? const <String>[]
                  : MainMapSearch.distinctSortedIller(
                      aramaIcinTumTesisler: data.aramaIcinTumTesisler,
                      misafirhaneler: data.misafirhaneler,
                    );

              return AnimatedBuilder(
                animation: listenable,
                builder: (context, _) {
                  final fuelRepo = FuelPriceRepository.instance;
                  final fuelSettings = fuelRepo.userSettings.value;
                  final fuelPrices = fuelRepo.prices.value;
                  final fuelUnitPrice = fuelRepo.effectiveUnitPrice();
                  final fuelTlPerKm = fuelRepo.effectiveTlPerKm();

                  final query = BudgetTripQuery(
                    departureProvince: _departure,
                    nights: _nights,
                    adults: _adults,
                    totalBudgetTl: _budgetTl,
                    profile: _profile,
                    institution: _institution,
                    transport: _transport,
                    fuelTlPerKm: fuelTlPerKm,
                  );
                  final result = BudgetTripPlanner.buildPlan(
                    query: query,
                    data: data,
                  );
                  final pricesReady = FacilityPriceRepository.instance.isReady;
                  final unlocked = _isProUnlocked;

                  return ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      28 + RotalinkShellScope.scrollBottomPadding(context),
                    ),
                    children: [
                      _WizardControlsCard(
                        departure: _departure,
                        provinces: provinces,
                        nights: _nights,
                        adults: _adults,
                        budgetTl: _budgetTl,
                        profile: _profile,
                        institution: _institution,
                        transport: _transport,
                        fuelSettings: fuelSettings,
                        fuelUnitPrice: fuelUnitPrice,
                        fuelTlPerKm: fuelTlPerKm,
                        quickDepartures: _quickDepartures,
                        budgetPresets: _budgetPresets,
                        minBudget: _minBudget,
                        maxBudget: _maxBudget,
                        onPickDeparture: () =>
                            unawaited(_pickDepartureProvince(provinces)),
                        onSelectDeparture: (city) =>
                            setState(() => _departure = city),
                        onChangeNights: (n) => setState(() => _nights = n),
                        onChangeAdults: (a) => setState(() => _adults = a),
                        onChangeBudget: (b) => setState(() => _budgetTl = b),
                        onChangeProfile: (p) => setState(() => _profile = p),
                        onPickInstitution: () => unawaited(_pickInstitution()),
                        onChangeTransport: (t) =>
                            setState(() => _transport = t),
                        onEditFuel: () => unawaited(_openFuelSettings()),
                      ),
                      const SizedBox(height: 16),
                      if (!pricesReady && result.packages.isEmpty)
                        _LoadingCard(loadFailed: FacilityPriceRepository.instance.loadFailed)
                      else if (result.packages.isEmpty)
                        _EmptyBudgetCard(
                          budgetTl: _budgetTl,
                          cheapestOverBudgetTotal:
                              result.cheapestOverBudgetTotal,
                          onApplySuggestedBudget: (next) => setState(
                            () => _budgetTl = next.clamp(
                              _minBudget,
                              _maxBudget,
                            ),
                          ),
                        )
                      else ...[
                        _ResultsSummaryRow(
                          cityCount: result.packages.length,
                          facilityCount: result.totalMatchingFacilities,
                          budgetTl: _budgetTl,
                        ),
                        const SizedBox(height: 10),
                        _HeroFreePackageCard(
                          package: result.packages.first,
                          departure: _departure,
                          nights: _nights,
                          adults: _adults,
                          transport: _transport,
                          onOpenFacility: () =>
                              widget.onOpenFacility(result.packages.first.facility),
                          onShowOtherFacilities:
                              result.packages.first.otherFacilities.isEmpty
                              ? null
                              : () => unawaited(
                                  _openProvinceFacilities(
                                    result.packages.first,
                                  ),
                                ),
                          onShare: () =>
                              unawaited(_sharePackage(result.packages.first)),
                          onOpenGuide: widget.onOpenGuide,
                        ),
                        if (result.packages.length > 1) ...[
                          const SizedBox(height: 14),
                          if (!unlocked)
                            _ProLockedPackagesCard(
                              lockedPackages: result.packages.sublist(1),
                              onOpenPro: widget.onOpenPro,
                            )
                          else ...[
                            Text(
                              'Diğer uygun bütçeli şehirler (${result.packages.length - 1})',
                              style: TextStyle(
                                color: AppColors.textStrongOf(context),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (var i = 1;
                                i < result.packages.length && i < 16;
                                i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _UnlockedPackageCard(
                                  rank: i + 1,
                                  package: result.packages[i],
                                  nights: _nights,
                                  adults: _adults,
                                  transport: _transport,
                                  onOpenFacility: () => widget.onOpenFacility(
                                    result.packages[i].facility,
                                  ),
                                  onShowOtherFacilities:
                                      result.packages[i].otherFacilities.isEmpty
                                      ? null
                                      : () => unawaited(
                                          _openProvinceFacilities(
                                            result.packages[i],
                                          ),
                                        ),
                                  onShare: () => unawaited(
                                    _sharePackage(result.packages[i]),
                                  ),
                                  onOpenGuide: widget.onOpenGuide,
                                ),
                              ),
                          ],
                        ],
                        const SizedBox(height: 10),
                        Text(
                          'Konaklama tutarları tesislere ait kayıtlı tarifelerden kişi başı/gece bazında, '
                          'araç yakıtı ise ${fuelSettings.fuelType.label} '
                          '(${_fmtDec(fuelSettings.consumptionPer100Km, 1)} ${fuelSettings.fuelType.unit}/100 km · '
                          '${_fmtDec(fuelUnitPrice, 2)} ₺/${fuelSettings.fuelType.unit} ≈ '
                          '${_fmtDec(fuelTlPerKm, 2)} ₺/km'
                          '${fuelPrices.guncelleme.isNotEmpty && fuelSettings.customUnitPrice == null ? ', ${fuelPrices.guncelleme}' : ''}'
                          ') üzerinden tahmini hesaplanır. Kesin ücret ve müsaitlik için tesisi arayarak teyit edin.',
                          style: TextStyle(
                            color: AppColors.textMutedOf(context),
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WizardControlsCard extends StatelessWidget {
  const _WizardControlsCard({
    required this.departure,
    required this.provinces,
    required this.nights,
    required this.adults,
    required this.budgetTl,
    required this.profile,
    required this.institution,
    required this.transport,
    required this.fuelSettings,
    required this.fuelUnitPrice,
    required this.fuelTlPerKm,
    required this.quickDepartures,
    required this.budgetPresets,
    required this.minBudget,
    required this.maxBudget,
    required this.onPickDeparture,
    required this.onSelectDeparture,
    required this.onChangeNights,
    required this.onChangeAdults,
    required this.onChangeBudget,
    required this.onChangeProfile,
    required this.onPickInstitution,
    required this.onChangeTransport,
    required this.onEditFuel,
  });

  final String departure;
  final List<String> provinces;
  final int nights;
  final int adults;
  final double budgetTl;
  final BestValueBasis profile;
  final PublicInstitution institution;
  final BudgetTransportMode transport;
  final FuelUserSettings fuelSettings;
  final double fuelUnitPrice;
  final double fuelTlPerKm;
  final List<String> quickDepartures;
  final List<double> budgetPresets;
  final double minBudget;
  final double maxBudget;
  final VoidCallback onPickDeparture;
  final ValueChanged<String> onSelectDeparture;
  final ValueChanged<int> onChangeNights;
  final ValueChanged<int> onChangeAdults;
  final ValueChanged<double> onChangeBudget;
  final ValueChanged<BestValueBasis> onChangeProfile;
  final VoidCallback onPickInstitution;
  final ValueChanged<BudgetTransportMode> onChangeTransport;
  final VoidCallback onEditFuel;

  @override
  Widget build(BuildContext context) {
    final surface = AppColors.surfaceOf(context);
    final border = AppColors.borderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Çıkış ili
          Row(
            children: [
              const Icon(
                Icons.trip_origin_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Çıkış ili',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: strong,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: TextButton.icon(
                  onPressed: provinces.isEmpty ? null : onPickDeparture,
                  icon: const Icon(Icons.location_city_rounded, size: 16),
                  label: Text(
                    departure,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    backgroundColor: AppColors.primarySoftOf(context),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final city in quickDepartures)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(city),
                      selected:
                          normalizeForSearch(departure) ==
                          normalizeForSearch(city),
                      onSelected: (_) => onSelectDeparture(city),
                      visualDensity: VisualDensity.compact,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.fieldFillOf(context),
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color:
                            normalizeForSearch(departure) ==
                                normalizeForSearch(city)
                            ? Colors.white
                            : strong,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      side: BorderSide(color: border),
                    ),
                  ),
                if (provinces.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(
                      Icons.search_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    label: const Text('Diğer iller'),
                    onPressed: onPickDeparture,
                    visualDensity: VisualDensity.compact,
                    backgroundColor: AppColors.fieldFillOf(context),
                    labelStyle: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Profil & Ulaşım
          Row(
            children: [
              Expanded(
                child: _MiniSegmented<BestValueBasis>(
                  value: profile,
                  leftValue: BestValueBasis.kamu,
                  leftLabel: 'Kamu',
                  rightValue: BestValueBasis.sivil,
                  rightLabel: 'Sivil',
                  onChanged: onChangeProfile,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniSegmented<BudgetTransportMode>(
                  value: transport,
                  leftValue: BudgetTransportMode.car,
                  leftLabel: 'Araçla',
                  rightValue: BudgetTransportMode.lodgingOnly,
                  rightLabel: 'Yol hariç',
                  onChanged: onChangeTransport,
                ),
              ),
            ],
          ),
          if (profile == BestValueBasis.kamu) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onPickInstitution,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.fieldFillOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.badge_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Kurumum: ${institution.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: strong,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoftOf(context),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        institution == PublicInstitution.genelKamu
                            ? 'Seç'
                            : 'Değiştir',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (transport == BudgetTransportMode.car) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onEditFuel,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.fieldFillOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.local_gas_station_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '${fuelSettings.fuelType.label} · '
                        '${_fmtDec(fuelSettings.consumptionPer100Km, 1)} ${fuelSettings.fuelType.unit}/100 km · '
                        '${_fmtDec(fuelUnitPrice, 2)} ₺ '
                        '(~${_fmtDec(fuelTlPerKm, 2)} ₺/km)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: strong,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoftOf(context),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'Değiştir',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // 3. Gece & Kişi
          Row(
            children: [
              Expanded(
                child: _CounterTile(
                  label: 'Gece',
                  valueText: '$nights gece',
                  canDec: nights > 1,
                  canInc: nights < 5,
                  onDec: () => onChangeNights(nights - 1),
                  onInc: () => onChangeNights(nights + 1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CounterTile(
                  label: 'Kişi',
                  valueText: '$adults kişi',
                  canDec: adults > 1,
                  canInc: adults < 4,
                  onDec: () => onChangeAdults(adults - 1),
                  onInc: () => onChangeAdults(adults + 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 4. Toplam Bütçe
          Row(
            children: [
              Expanded(
                child: Text(
                  transport == BudgetTransportMode.car
                      ? 'Toplam bütçem (konaklama + yakıt)'
                      : 'Konaklama bütçem',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                formatTl(budgetTl),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primary,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.14),
            ),
            child: Slider(
              min: minBudget,
              max: maxBudget,
              divisions: ((maxBudget - minBudget) / 500).round(),
              value: budgetTl.clamp(minBudget, maxBudget),
              onChanged: (v) => onChangeBudget((v / 500).round() * 500.0),
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in budgetPresets)
                ChoiceChip(
                  label: Text(formatTl(preset)),
                  selected: (budgetTl - preset).abs() < 1,
                  onSelected: (_) => onChangeBudget(preset),
                  visualDensity: VisualDensity.compact,
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.fieldFillOf(context),
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(
                    color: (budgetTl - preset).abs() < 1
                        ? Colors.white
                        : strong,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  side: BorderSide(color: border),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniSegmented<T> extends StatelessWidget {
  const _MiniSegmented({
    required this.value,
    required this.leftValue,
    required this.leftLabel,
    required this.rightValue,
    required this.rightLabel,
    required this.onChanged,
  });

  final T value;
  final T leftValue;
  final String leftLabel;
  final T rightValue;
  final String rightLabel;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.fieldFillOf(context);
    final border = AppColors.borderOf(context);

    Widget item(T itemVal, String label) {
      final selected = value == itemVal;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(itemVal),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textStrongOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          item(leftValue, leftLabel),
          item(rightValue, rightLabel),
        ],
      ),
    );
  }
}

class _CounterTile extends StatelessWidget {
  const _CounterTile({
    required this.label,
    required this.valueText,
    required this.canDec,
    required this.canInc,
    required this.onDec,
    required this.onInc,
  });

  final String label;
  final String valueText;
  final bool canDec;
  final bool canInc;
  final VoidCallback onDec;
  final VoidCallback onInc;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.fieldFillOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textMutedOf(context),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    valueText,
                    maxLines: 1,
                    style: TextStyle(
                      color: AppColors.textStrongOf(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _SmallIconBtn(
            icon: Icons.remove_rounded,
            enabled: canDec,
            onTap: onDec,
          ),
          const SizedBox(width: 4),
          _SmallIconBtn(
            icon: Icons.add_rounded,
            enabled: canInc,
            onTap: onInc,
          ),
        ],
      ),
    );
  }
}

class _SmallIconBtn extends StatelessWidget {
  const _SmallIconBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled
          ? AppColors.surfaceOf(context)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Icon(
            icon,
            size: 16,
            color: enabled
                ? AppColors.primary
                : AppColors.textMutedOf(context).withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}

class _ResultsSummaryRow extends StatelessWidget {
  const _ResultsSummaryRow({
    required this.cityCount,
    required this.facilityCount,
    required this.budgetTl,
  });

  final int cityCount;
  final int facilityCount;
  final double budgetTl;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_rounded,
          size: 18,
          color: Color(0xFF15803D),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$cityCount şehirde bütçene uygun hazır tatil ($facilityCount tesis)',
            style: TextStyle(
              color: AppColors.textStrongOf(context),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroFreePackageCard extends StatelessWidget {
  const _HeroFreePackageCard({
    required this.package,
    required this.departure,
    required this.nights,
    required this.adults,
    required this.transport,
    required this.onOpenFacility,
    required this.onShare,
    this.onShowOtherFacilities,
    this.onOpenGuide,
  });

  final BudgetTripPackage package;
  final String departure;
  final int nights;
  final int adults;
  final BudgetTransportMode transport;
  final VoidCallback onOpenFacility;
  final VoidCallback onShare;
  final VoidCallback? onShowOtherFacilities;
  final ValueChanged<GuideItem>? onOpenGuide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF00525E), Color(0xFF007B8A), Color(0xFF128070)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33005965),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFC107),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'BÜTÇENE TAM UYGUN #1 · ÜCRETSİZ ÖNERİ',
                style: TextStyle(
                  color: Color(0xFF142124),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${package.province} Tatil Paketi',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w900,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            package.facility.isim.trim(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.94),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (package.facility.tip.trim().isNotEmpty)
                _WhiteMeta(
                  icon: Icons.bed_rounded,
                  text: package.facility.tip.trim(),
                ),
              if (package.usedInstitutionTariff)
                const _WhiteMeta(
                  icon: Icons.verified_user_rounded,
                  text: 'Kurum tarifesi',
                ),
              if (package.oneWayRoadKm != null)
                _WhiteMeta(
                  icon: Icons.directions_car_rounded,
                  text: '$departure → ~${package.oneWayRoadKm} km',
                ),
              if (package.otherFacilitiesInProvince > 0)
                GestureDetector(
                  onTap: onShowOtherFacilities,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.apartment_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '+${package.otherFacilitiesInProvince} tesis daha gör',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Maliyet dökümü
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Column(
              children: [
                _WhiteCostRow(
                  label: 'Konaklama ($adults kişi × $nights gece)',
                  value: formatTl(package.stayCost),
                ),
                if (transport == BudgetTransportMode.car &&
                    package.oneWayRoadKm != null) ...[
                  const SizedBox(height: 5),
                  _WhiteCostRow(
                    label:
                        'Tahmini gidiş-dönüş yakıt (~${package.oneWayRoadKm! * 2} km)',
                    value: '~${formatTl(package.roundTripFuelCost)}',
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tahmini Toplam',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '~${formatTl(package.estimatedTotal)}',
                      style: const TextStyle(
                        color: Color(0xFFFFD54F),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                if (package.remainingBudget >= 100) ...[
                  const SizedBox(height: 9),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFF86EFAC).withValues(alpha: 0.55),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 18,
                          color: Color(0xFF86EFAC),
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: Text(
                            'Bütçenden cebinde kalır',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          formatTl(package.remainingBudget),
                          style: const TextStyle(
                            color: Color(0xFF86EFAC),
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (package.geziHighlights.isNotEmpty ||
              package.relatedGuides.isNotEmpty ||
              package.campCount > 0) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final spot in package.geziHighlights)
                  _HeroChip(icon: Icons.place_outlined, label: spot),
                for (final guide in package.relatedGuides)
                  GestureDetector(
                    onTap: onOpenGuide == null
                        ? null
                        : () => onOpenGuide!(guide),
                    child: _HeroChip(
                      icon: Icons.card_giftcard_rounded,
                      label: guide.effectiveBadge,
                    ),
                  ),
                if (package.campCount > 0)
                  _HeroChip(
                    icon: Icons.terrain_rounded,
                    label: '${package.campCount} kamp alanı',
                  ),
              ],
            ),
          ],

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: onOpenFacility,
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Tesisi İncele', maxLines: 1),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE65100),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: onShare,
                  icon: const Icon(Icons.share_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Paylaş', maxLines: 1),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhiteMeta extends StatelessWidget {
  const _WhiteMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: Colors.white.withValues(alpha: 0.85)),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _WhiteCostRow extends StatelessWidget {
  const _WhiteCostRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 12,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProLockedPackagesCard extends StatelessWidget {
  const _ProLockedPackagesCard({
    required this.lockedPackages,
    required this.onOpenPro,
  });

  final List<BudgetTripPackage> lockedPackages;
  final VoidCallback onOpenPro;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? const Color(0xFF261E14) : const Color(0xFFFFF8EE);
    final border = const Color(0xFFE65100).withValues(alpha: isDark ? 0.4 : 0.3);
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);
    final maxSavings = lockedPackages.fold<double>(
      0,
      (prev, p) => p.remainingBudget > prev ? p.remainingBudget : prev,
    );

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 19,
                color: Color(0xFFE65100),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '+${lockedPackages.length} Şehirde Daha Bütçene Uygun Tatil Var',
                  style: TextStyle(
                    color: strong,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE65100),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'PRO',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final pkg in lockedPackages.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: AppColors.surfaceOf(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppColors.borderOf(context)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onOpenPro,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                pkg.province,
                                style: TextStyle(
                                  color: strong,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                BudgetTripPlanner.maskedFacilityName(
                                  pkg.facility,
                                ),
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '~${formatTl(pkg.estimatedTotal)}',
                              style: const TextStyle(
                                color: Color(0xFF15803D),
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (pkg.remainingBudget >= 100)
                              Text(
                                '${formatTl(pkg.remainingBudget)} cebinde',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFF86EFAC)
                                      : const Color(0xFF15803D),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              )
                            else if (pkg.oneWayRoadKm != null)
                              Text(
                                '~${pkg.oneWayRoadKm} km',
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.lock_open_rounded,
                          size: 16,
                          color: Color(0xFFE65100),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (lockedPackages.length > 4)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                've ${lockedPackages.length - 4} şehir daha…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (maxSavings >= 200) ...[
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF132C1E)
                    : const Color(0xFFE8F7EE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 18,
                    color: isDark
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFF15803D),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Diğer şehirlerde de ${formatTl(maxSavings)}’ye kadar bütçen cebinde kalır',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFFDCFCE7)
                            : const Color(0xFF14532D),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ] else
            const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: onOpenPro,
            icon: const Icon(Icons.workspace_premium_rounded, size: 19),
            label: const Text('Tüm Bütçe Rotalarını Aç (Pro)'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE65100),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
              textStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Seçtiğiniz Pro paketi kapsamındaki tesis haklarınızla detayları inceleyin',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnlockedPackageCard extends StatelessWidget {
  const _UnlockedPackageCard({
    required this.rank,
    required this.package,
    required this.nights,
    required this.adults,
    required this.transport,
    required this.onOpenFacility,
    required this.onShare,
    this.onShowOtherFacilities,
    this.onOpenGuide,
  });

  final int rank;
  final BudgetTripPackage package;
  final int nights;
  final int adults;
  final BudgetTransportMode transport;
  final VoidCallback onOpenFacility;
  final VoidCallback onShare;
  final VoidCallback? onShowOtherFacilities;
  final ValueChanged<GuideItem>? onOpenGuide;

  @override
  Widget build(BuildContext context) {
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);
    final isDark = AppColors.isDark(context);

    return Material(
      color: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenFacility,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoftOf(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '#$rank · ${package.province}',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (package.remainingBudget >= 100)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF132C1E)
                            : const Color(0xFFE8F7EE),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${formatTl(package.remainingBudget)} cebinde kalır',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFF15803D),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                package.facility.isim.trim(),
                style: TextStyle(
                  color: strong,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (package.facility.tip.trim().isNotEmpty ||
                  package.oneWayRoadKm != null ||
                  package.otherFacilitiesInProvince > 0) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (package.facility.tip.trim().isNotEmpty ||
                        package.oneWayRoadKm != null)
                      Text(
                        [
                          if (package.facility.tip.trim().isNotEmpty)
                            package.facility.tip.trim(),
                          if (package.usedInstitutionTariff) 'Kurum tarifesi',
                          if (package.oneWayRoadKm != null)
                            '~${package.oneWayRoadKm} km',
                        ].join(' · '),
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (package.otherFacilitiesInProvince > 0)
                      GestureDetector(
                        onTap: onShowOtherFacilities,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoftOf(context),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '+${package.otherFacilitiesInProvince} tesis daha gör',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.fieldFillOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderOf(context)),
                ),
                child: Column(
                  children: [
                    _SurfaceCostRow(
                      label: 'Konaklama ($adults kişi × $nights gece)',
                      value: formatTl(package.stayCost),
                    ),
                    if (transport == BudgetTransportMode.car &&
                        package.oneWayRoadKm != null) ...[
                      const SizedBox(height: 4),
                      _SurfaceCostRow(
                        label:
                            'Tahmini gidiş-dönüş yakıt (~${package.oneWayRoadKm! * 2} km)',
                        value: '~${formatTl(package.roundTripFuelCost)}',
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Divider(
                        height: 1,
                        color: AppColors.borderOf(context),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tahmini Toplam',
                            style: TextStyle(
                              color: strong,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '~${formatTl(package.estimatedTotal)}',
                          style: const TextStyle(
                            color: Color(0xFF15803D),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (package.geziHighlights.isNotEmpty ||
                  package.relatedGuides.isNotEmpty ||
                  package.campCount > 0) ...[
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final spot in package.geziHighlights)
                      _SurfaceTagChip(icon: Icons.place_outlined, label: spot),
                    for (final guide in package.relatedGuides)
                      GestureDetector(
                        onTap: onOpenGuide == null
                            ? null
                            : () => onOpenGuide!(guide),
                        child: _SurfaceTagChip(
                          icon: Icons.card_giftcard_rounded,
                          label: guide.effectiveBadge,
                        ),
                      ),
                    if (package.campCount > 0)
                      _SurfaceTagChip(
                        icon: Icons.terrain_rounded,
                        label: '${package.campCount} kamp alanı',
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: onOpenFacility,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: const Text(
                        'Tesisi İncele',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: onShare,
                    tooltip: 'Planı paylaş',
                    icon: const Icon(
                      Icons.share_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SurfaceCostRow extends StatelessWidget {
  const _SurfaceCostRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: AppColors.textMutedOf(context),
              fontSize: 11.5,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppColors.textStrongOf(context),
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SurfaceTagChip extends StatelessWidget {
  const _SurfaceTagChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primarySoftOf(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: AppColors.primary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.loadFailed});

  final bool loadFailed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        children: [
          if (!loadFailed) ...[
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 12),
            Text(
              'Güncel tesis fiyatları yükleniyor…',
              style: TextStyle(
                color: AppColors.textStrongOf(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ] else ...[
            const Icon(
              Icons.wifi_off_rounded,
              size: 36,
              color: AppColors.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'Fiyat listesi indirilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMutedOf(context)),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () =>
                  unawaited(FacilityPriceRepository.instance.ensureLocalDataReady()),
              child: const Text('Tekrar dene'),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyBudgetCard extends StatelessWidget {
  const _EmptyBudgetCard({
    required this.budgetTl,
    required this.cheapestOverBudgetTotal,
    required this.onApplySuggestedBudget,
  });

  final double budgetTl;
  final double? cheapestOverBudgetTotal;
  final ValueChanged<double> onApplySuggestedBudget;

  @override
  Widget build(BuildContext context) {
    final suggested = cheapestOverBudgetTotal == null
        ? null
        : ((cheapestOverBudgetTotal! / 500).ceil() * 500.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.travel_explore_rounded,
            size: 40,
            color: AppColors.primary,
          ),
          const SizedBox(height: 10),
          Text(
            '${formatTl(budgetTl)} bütçe içinde paket bulunamadı',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textStrongOf(context),
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            suggested != null
                ? 'Seçtiğiniz gece/kişi için en uygun gerçek paket ~${formatTl(cheapestOverBudgetTotal!)} tutarından başlıyor.'
                : 'Gece/kişi sayısını azaltmayı veya bütçeyi artırmayı deneyebilirsiniz.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMutedOf(context),
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (suggested != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => onApplySuggestedBudget(suggested),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: Text('Bütçeyi ${formatTl(suggested)} yap'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProvincePickerSheet extends StatefulWidget {
  const _ProvincePickerSheet({
    required this.provinces,
    required this.selected,
  });

  final List<String> provinces;
  final String selected;

  @override
  State<_ProvincePickerSheet> createState() => _ProvincePickerSheetState();
}

class _ProvincePickerSheetState extends State<_ProvincePickerSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = normalizeForSearch(_query);
    final filtered = q.isEmpty
        ? widget.provinces
        : widget.provinces
              .where((p) => normalizeForSearch(p).contains(q))
              .toList();

    return Material(
      color: AppColors.surfaceOf(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderOf(context),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Çıkış ilini ara…',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primary,
                  ),
                  filled: true,
                  fillColor: AppColors.fieldFillOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, idx) {
                  final il = filtered[idx];
                  final isSel =
                      normalizeForSearch(il) ==
                      normalizeForSearch(widget.selected);
                  return ListTile(
                    title: Text(
                      il,
                      style: TextStyle(
                        fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                        color: isSel
                            ? AppColors.primary
                            : AppColors.textStrongOf(context),
                      ),
                    ),
                    trailing: isSel
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(il),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstitutionPickerSheet extends StatefulWidget {
  const _InstitutionPickerSheet({required this.selected});

  final PublicInstitution selected;

  @override
  State<_InstitutionPickerSheet> createState() =>
      _InstitutionPickerSheetState();
}

class _InstitutionPickerSheetState extends State<_InstitutionPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final normQ = normalizeForSearch(_query);
    final filtered = normQ.isEmpty
        ? PublicInstitution.values
        : PublicInstitution.values
              .where((i) => normalizeForSearch(i.label).contains(normQ))
              .toList(growable: false);
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);
    final border = AppColors.borderOf(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Kurumumu Seç',
                    style: TextStyle(
                      color: strong,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Kendi kurumunuzun tesislerinde Kurum Personeli tarifesi, diğer tesislerde Kamu tarifesi uygulanır.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Kurum ara (ör. MEB, Polis, TSK, DSİ)…',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primary,
                  ),
                  filled: true,
                  fillColor: AppColors.fieldFillOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, idx) {
                  final inst = filtered[idx];
                  final isSel = inst == widget.selected;
                  return ListTile(
                    title: Text(
                      inst.label,
                      style: TextStyle(
                        fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                        color: isSel ? AppColors.primary : strong,
                      ),
                    ),
                    trailing: isSel
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(inst),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmtDec(double value, int decimals) =>
    value.toStringAsFixed(decimals).replaceAll('.', ',');

class _FuelSettingsSheet extends StatefulWidget {
  const _FuelSettingsSheet({required this.prices, required this.initial});

  final FuelPricesSnapshot prices;
  final FuelUserSettings initial;

  @override
  State<_FuelSettingsSheet> createState() => _FuelSettingsSheetState();
}

class _FuelSettingsSheetState extends State<_FuelSettingsSheet> {
  late FuelType _type;
  late double _consumption;
  double? _customPrice;
  late final TextEditingController _priceController;

  @override
  void initState() {
    super.initState();
    _type = widget.initial.fuelType;
    _consumption = widget.initial.consumptionPer100Km.clamp(
      _type.minConsumption,
      _type.maxConsumption,
    );
    _customPrice = widget.initial.customUnitPrice;
    _priceController = TextEditingController(
      text: _customPrice != null
          ? _customPrice!.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  double get _autoPrice => widget.prices.unitPriceFor(_type);
  double get _effectivePrice => _customPrice ?? _autoPrice;
  double get _tlPerKm => (_consumption / 100.0) * _effectivePrice;

  void _selectType(FuelType next) {
    setState(() {
      _type = next;
      _consumption = next.defaultConsumptionPer100Km;
      _customPrice = null;
      _priceController.clear();
    });
  }

  void _onPriceTyped(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.');
    if (cleaned.isEmpty) {
      setState(() => _customPrice = null);
      return;
    }
    final parsed = double.tryParse(cleaned);
    if (parsed != null && parsed >= 1 && parsed <= 500) {
      setState(() => _customPrice = parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);
    final border = AppColors.borderOf(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceOf(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.local_gas_station_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Araç Yakıt & Tüketim Ayarı',
                      style: TextStyle(
                        color: strong,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoftOf(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '~${_fmtDec(_tlPerKm, 2)} ₺/km',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Yakıt türü',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in FuelType.values)
                    ChoiceChip(
                      label: Text(
                        '${t.label} (${_fmtDec(widget.prices.unitPriceFor(t), 2)} ₺)',
                      ),
                      selected: _type == t,
                      onSelected: (_) => _selectType(t),
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.fieldFillOf(context),
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color: _type == t ? Colors.white : strong,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      side: BorderSide(color: border),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Ortalama tüketim',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${_fmtDec(_consumption, 1)} ${_type.unit} / 100 km',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: AppColors.primary,
                  thumbColor: AppColors.primary,
                  overlayColor: AppColors.primary.withValues(alpha: 0.14),
                ),
                child: Slider(
                  min: _type.minConsumption,
                  max: _type.maxConsumption,
                  divisions:
                      ((_type.maxConsumption - _type.minConsumption) * 2)
                          .round(),
                  value: _consumption.clamp(
                    _type.minConsumption,
                    _type.maxConsumption,
                  ),
                  onChanged: (v) =>
                      setState(() => _consumption = (v * 2).round() / 2.0),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Pompa birim fiyatı (isteğe bağlı özel fiyat)',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: _onPriceTyped,
                decoration: InputDecoration(
                  hintText:
                      'Otomatik güncel: ${_fmtDec(_autoPrice, 2)} ₺/${_type.unit}',
                  suffixText: '₺/${_type.unit}',
                  filled: true,
                  fillColor: AppColors.fieldFillOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: border),
                  ),
                ),
              ),
              if (widget.prices.guncelleme.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Güncel referans: ${widget.prices.kaynak} · ${widget.prices.guncelleme}',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    ),
                    if (_customPrice != null)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _customPrice = null;
                            _priceController.clear();
                          });
                        },
                        child: const Text(
                          'Otomatiğe dön',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(
                  FuelUserSettings(
                    fuelType: _type,
                    consumptionPer100Km: _consumption,
                    customUnitPrice: _customPrice,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: const Text('Uygula'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProvinceFacilitiesSheet extends StatelessWidget {
  const _ProvinceFacilitiesSheet({
    required this.package,
    required this.nights,
    required this.adults,
    required this.transport,
  });

  final BudgetTripPackage package;
  final int nights;
  final int adults;
  final BudgetTransportMode transport;

  @override
  Widget build(BuildContext context) {
    final strong = AppColors.textStrongOf(context);
    final muted = AppColors.textMutedOf(context);
    final border = AppColors.borderOf(context);

    final allOptions = <BudgetFacilityOption>[
      BudgetFacilityOption(
        facility: package.facility,
        perPersonNightPrice: package.perPersonNightPrice,
        stayCost: package.stayCost,
        oneWayRoadKm: package.oneWayRoadKm,
        roundTripFuelCost: package.roundTripFuelCost,
        estimatedTotal: package.estimatedTotal,
        hasReservationChannel: package.hasReservationChannel,
        isConfirmedPrice: package.isConfirmedPrice,
      ),
      ...package.otherFacilities,
    ];

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${package.province} — Bütçene Uygun Tesisler (${allOptions.length})',
                    style: TextStyle(
                      color: strong,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Herhangi bir tesise dokunarak telefon, yol tarifi, rezervasyon ve tüm detayları görebilirsiniz.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: border),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                itemCount: allOptions.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final opt = allOptions[idx];
                  return Material(
                    color: AppColors.fieldFillOf(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(opt.facility),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.facility.isim.trim(),
                                    style: TextStyle(
                                      color: strong,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    transport == BudgetTransportMode.car &&
                                            opt.oneWayRoadKm != null
                                        ? 'Konaklama ${formatTl(opt.stayCost)} + Yakıt ~${formatTl(opt.roundTripFuelCost)}'
                                        : '$adults kişi × $nights gece: ${formatTl(opt.stayCost)}',
                                    style: TextStyle(color: muted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '~${formatTl(opt.estimatedTotal)}',
                                  style: const TextStyle(
                                    color: Color(0xFF15803D),
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'İncele ›',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
