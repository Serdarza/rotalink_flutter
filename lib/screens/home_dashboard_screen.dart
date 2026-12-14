import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../billing/pro_service.dart';
import '../data/firebase_rota_repository.dart';
import '../data/guide_engagement_store.dart';
import '../data/guide_repository.dart';
import '../data/hediyelik_repository.dart';
import '../models/guide_item.dart';
import '../models/misafirhane.dart';
import '../data/kamp_repository.dart';
import '../data/recent_search_store.dart';
import '../navigation/rotalink_shell_routes.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../theme/system_ui.dart';
import '../utils/main_map_search.dart';
import '../widgets/custom_search_bar.dart';
import '../widgets/rotalink_app_drawer.dart';
import '../widgets/rotalink_app_header.dart';
import '../widgets/map_weather_chip.dart';
import '../widgets/nationwide_price_sheet.dart';
import '../widgets/weather_bottom_sheet.dart';
import '../widgets/budget_trip_home_card.dart';
import '../widgets/home_guides_strip.dart';
import '../widgets/home_photo_discover_card.dart';
import '../widgets/winter_discover_home_card.dart';

/// Haritayı özellik olarak koruyan, uygulamanın yeni ana giriş ekranı.
///
/// Bu ekran yalnızca sunum ve yönlendirme yapar. Tüm veri işlemleri mevcut
/// repository ve harita ekranındaki akışlarda kalır.
class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({
    super.key,
    required this.repository,
    required this.onOpenMap,
    required this.onOpenSearch,
    required this.onSubmitQuery,
    required this.onOpenCategory,
    required this.onOpenFavorites,
    required this.onOpenRoutePlan,
    required this.onOpenDiscover,
    required this.onOpenNamedRoute,
    required this.onOpenKami,
    this.onOpenGuides,
    this.onOpenGuide,
  });

  final FirebaseRotaRepository repository;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenSearch;
  final ValueChanged<String> onSubmitQuery;
  final ValueChanged<int> onOpenCategory;
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenRoutePlan;
  final VoidCallback onOpenDiscover;
  final ValueChanged<String> onOpenNamedRoute;
  final VoidCallback onOpenKami;
  final VoidCallback? onOpenGuides;
  final ValueChanged<GuideItem>? onOpenGuide;

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _searchController = TextEditingController();
  late final Stream<RotaDataState> _dataStream;

  @override
  void initState() {
    super.initState();
    _dataStream = widget.repository.watchRoot();
    unawaited(RecentSearchStore.instance.ensureLoaded());
    unawaited(RotalinkSystemUi.applyEdgeToEdge());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(HediyelikRepository.instance.ensureLoaded());
      unawaited(KampRepository.instance.ensureLoaded());
      unawaited(GuideRepository.instance.ensureLocalDataReady());
      unawaited(GuideEngagementStore.instance.ensureLoaded());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _submitSearch() {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      widget.onOpenSearch();
      return;
    }
    widget.onSubmitQuery(query);
  }

  Future<void> _openWeather() => showWeatherBottomSheet(context);

  Future<void> _openPriceBrowse(RotaDataState? data) {
    final facilities = data == null
        ? const <Misafirhane>[]
        : (data.aramaIcinTumTesisler.isNotEmpty
              ? data.aramaIcinTumTesisler
              : data.misafirhaneler);
    return showNationwidePriceSheet(
      context,
      facilities: facilities,
      onOpenPro: () => widget.onOpenNamedRoute(RotalinkShellRoutes.pro),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: RotalinkSystemUi.forBrightness(Theme.of(context).brightness),
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: AraUi.pageOf(context),
        drawer: RotalinkAppDrawer(
          onOpenRoute: widget.onOpenNamedRoute,
          onOpenWeather: () => unawaited(_openWeather()),
        ),
        body: SafeArea(
          bottom: false,
          child: StreamBuilder<RotaDataState>(
            stream: _dataStream,
            initialData: widget.repository.currentState,
            builder: (context, snapshot) {
              final data = snapshot.data;
              final iller = data == null
                  ? const <String>[]
                  : MainMapSearch.distinctSortedIller(
                      aramaIcinTumTesisler: data.aramaIcinTumTesisler,
                      misafirhaneler: data.misafirhaneler,
                    );
              return CustomScrollView(
                clipBehavior: Clip.none,
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader(context, data)),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    sliver: SliverList.list(
                      children: [
                        _WelcomeHeader(
                          controller: _searchController,
                          ilOptionsSorted: iller,
                          onSubmitted: _submitSearch,
                        ),
                        const SizedBox(height: 12),
                        _KonaklamaHeroAndChips(
                          data: data,
                          onSelected: widget.onOpenCategory,
                        ),
                        const SizedBox(height: 12),
                        BudgetTripHomeCard(
                          onTap: () => widget.onOpenNamedRoute(
                            RotalinkShellRoutes.budgetTrip,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _DiscoverPairRow(
                          onOpenMap: widget.onOpenMap,
                          onOpenWinter: () => widget.onOpenNamedRoute(
                            RotalinkShellRoutes.winterDiscover,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const _SectionTitle(title: 'Hızlı işlemler'),
                        const SizedBox(height: 10),
                        _QuickActions(
                          onRoute: () => widget.onOpenNamedRoute(
                            RotalinkShellRoutes.nearby,
                          ),
                          onPrice: () => unawaited(_openPriceBrowse(data)),
                          onWeather: () => unawaited(_openWeather()),
                          onHolidays: () => widget.onOpenNamedRoute(
                            RotalinkShellRoutes.holidays,
                          ),
                        ),
                        HomeGuidesStrip(
                          onOpenAll: () {
                            final cb = widget.onOpenGuides;
                            if (cb != null) {
                              cb();
                            } else {
                              widget.onOpenNamedRoute(RotalinkShellRoutes.guides);
                            }
                          },
                          onOpenGuide: (guide) {
                            final cb = widget.onOpenGuide;
                            if (cb != null) {
                              cb(guide);
                            } else {
                              widget.onOpenNamedRoute(
                                RotalinkShellRoutes.guideDetail,
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 20),
                        _RecentSearches(onSelect: widget.onSubmitQuery),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, RotaDataState? data) {
    return RotalinkAppHeader(
      onMenu: () => _scaffoldKey.currentState?.openDrawer(),
      trailing: MapWeatherChip(compact: true, rotaData: data),
    );
  }
}

String _formatTurkishDate(DateTime date) {
  const months = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];
  const weekdays = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ];
  final day = date.day.toString().padLeft(2, '0');
  return '$day ${months[date.month - 1]} ${weekdays[date.weekday - 1]}';
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({
    required this.controller,
    required this.ilOptionsSorted,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final List<String> ilOptionsSorted;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final dateLabel = _formatTurkishDate(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dateLabel,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Türkiye’yi birlikte keşfedelim',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        CustomSearchBar(
          controller: controller,
          ilOptionsSorted: ilOptionsSorted,
          onSubmitted: onSubmitted,
          ignoreKeyboardInset: true,
          emphasized: true,
          compactHome: true,
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
      ],
    );
  }
}

class _KonaklamaHeroAndChips extends StatelessWidget {
  const _KonaklamaHeroAndChips({required this.data, required this.onSelected});

  final RotaDataState? data;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final konaklamaCount = d == null
        ? null
        : MainMapSearch.tesisKaynagiArama(
            aramaIcinTumTesisler: d.aramaIcinTumTesisler,
            misafirhaneler: d.misafirhaneler,
          ).length;

    const secondaryCategories = [
      (1, 'Gezi', Icons.landscape_rounded, Color(0xFF2E7D32)),
      (2, 'Yemek', Icons.restaurant_rounded, Color(0xFFE65100)),
      (3, 'Sosyal', Icons.apartment_rounded, Color(0xFF5E35B1)),
      (4, 'Hediyelik', Icons.card_giftcard_rounded, Color(0xFFAD1457)),
      (5, 'Kamp', Icons.park_rounded, Color(0xFF558B2F)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: const Color(0xFF005B6B),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/home_categories/konaklama.webp',
                  fit: BoxFit.cover,
                  cacheWidth: 1024,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0, 0.58, 1],
                      colors: [
                        const Color(0xFF004754).withValues(alpha: 0.94),
                        const Color(0xFF006B7D).withValues(alpha: 0.80),
                        const Color(0xFF004E5C).withValues(alpha: 0.45),
                      ],
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => onSelected(0),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  konaklamaCount != null && konaklamaCount > 0
                                      ? '$konaklamaCount KAMU MİSAFİRHANESİ'
                                      : '81 İLDE KAMU MİSAFİRHANELERİ',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Konaklama',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.3,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'Öğretmenevi, polisevi, uygulama oteli',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFFEBF5F7),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'İncele',
                                style: TextStyle(
                                  color: Color(0xFF005B6B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              SizedBox(width: 3),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 15,
                                color: Color(0xFF005B6B),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (var i = 0; i < secondaryCategories.length; i++) ...[
                if (i > 0) const SizedBox(width: 7),
                _CompactCategoryChip(
                  label: secondaryCategories[i].$2,
                  icon: secondaryCategories[i].$3,
                  color: secondaryCategories[i].$4,
                  onTap: () => onSelected(secondaryCategories[i].$1),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactCategoryChip extends StatelessWidget {
  const _CompactCategoryChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceOf(context),
      shape: StadiumBorder(side: BorderSide(color: AppColors.borderOf(context))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textStrongOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverPairRow extends StatelessWidget {
  const _DiscoverPairRow({
    required this.onOpenMap,
    required this.onOpenWinter,
  });

  final VoidCallback onOpenMap;
  final VoidCallback onOpenWinter;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MapDiscoverCard(onTap: onOpenMap, compactTile: true),
              const SizedBox(height: 10),
              WinterDiscoverHomeCard(onTap: onOpenWinter, compactTile: true),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MapDiscoverCard(onTap: onOpenMap, compactTile: true),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: WinterDiscoverHomeCard(
                onTap: onOpenWinter,
                compactTile: true,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MapDiscoverCard extends StatelessWidget {
  const _MapDiscoverCard({required this.onTap, this.compactTile = false});

  final VoidCallback onTap;
  final bool compactTile;

  @override
  Widget build(BuildContext context) {
    return HomePhotoDiscoverCard(
      title: 'Haritada keşfet',
      subtitle: compactTile
          ? 'Tüm tesisleri haritada gör'
          : 'Yakınındaki yerleri ve tesisleri haritada görün.',
      actionLabel: 'Haritayı aç',
      imageAsset: 'assets/images/home_discover/map.webp',
      icon: Icons.map_rounded,
      accent: const Color(0xFF007B8F),
      onTap: onTap,
      compactTile: compactTile,
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onRoute,
    required this.onPrice,
    required this.onWeather,
    required this.onHolidays,
  });

  final VoidCallback onRoute;
  final VoidCallback onPrice;
  final VoidCallback onWeather;
  final VoidCallback onHolidays;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final fontExtra = MediaQuery.textScalerOf(context).scale(12) - 12;
        final columns = constraints.maxWidth < 320 || fontExtra > 3 ? 2 : 4;
        return GridView.count(
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 112 + fontExtra.clamp(0, 30) * 2,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _QuickAction(
              icon: Icons.location_on_rounded,
              label: 'Yakınımdaki\nMisafirhaneler',
              color: const Color(0xFF1565C0),
              background: const Color(0xFFE3F0FF),
              imageAsset: 'assets/images/home_categories/konaklama.webp',
              onTap: onRoute,
            ),
            ValueListenableBuilder<bool>(
              valueListenable: ProService.instance.isPro,
              builder: (_, _, _) {
                final pro = ProService.instance.hasProAccess;
                return _QuickAction(
                  icon: Icons.payments_rounded,
                  label: 'Fiyat',
                  color: dark
                      ? const Color(0xFFF2C14E)
                      : const Color(0xFFB8860B),
                  background: dark
                      ? const Color(0xFF3A2E14)
                      : const Color(0xFFFFF3D0),
                  imageAsset: 'assets/images/home_discover/prices.webp',
                  badge: pro ? null : 'Pro',
                  onTap: onPrice,
                );
              },
            ),
            _QuickAction(
              icon: Icons.cloud_rounded,
              label: 'Meteoroloji',
              color: const Color(0xFF00838F),
              background: const Color(0xFFD7F4F7),
              imageAsset: 'assets/images/home_discover/weather.webp',
              onTap: onWeather,
            ),
            _QuickAction(
              icon: Icons.calendar_month_rounded,
              label: 'Tatiller',
              color: const Color(0xFFEF6C00),
              background: const Color(0xFFFFE8CC),
              imageAsset: 'assets/images/home_discover/holidays.webp',
              onTap: onHolidays,
            ),
          ],
        );
      },
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.imageAsset,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;
  final String imageAsset;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final shade = Color.lerp(color, const Color(0xFF0B1823), 0.7)!;
    return Material(
      color: AppColors.isDark(context) ? shade : background,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            imageAsset,
            fit: BoxFit.cover,
            cacheWidth: 360,
            excludeFromSemantics: true,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.4, 1],
                colors: [
                  const Color(0x22000000),
                  shade.withValues(alpha: 0.1),
                  shade,
                ],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Icon(icon, color: Colors.white, size: 18),
                    ),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        label,
                        maxLines: label.contains('\n') ? 2 : 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              top: 6,
              right: 6,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDC83),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge!,
                    style: const TextStyle(
                      color: Color(0xFF503608),
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentSearches extends StatelessWidget {
  const _RecentSearches({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RecentSearchEntry>>(
      valueListenable: RecentSearchStore.instance.items,
      builder: (context, queries, _) {
        final recent = queries.take(RecentSearchStore.maxItems).toList();
        return Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.isDark(context)
                            ? AppColors.darkPrimarySoft
                            : AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.history_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Son aramalar',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            recent.isEmpty
                                ? 'Aradığınız yerler burada durur'
                                : 'Kaldığınız yerden devam edin',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Bir il, ilçe veya tesis arayın. Son üç aramanız kısayol olarak burada görünür.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                for (var i = 0; i < recent.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 60,
                      color: AppColors.borderOf(context),
                    ),
                  _RecentSearchRow(
                    entry: recent[i],
                    onTap: () => onSelect(recent[i].query),
                  ),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _RecentSearchRow extends StatelessWidget {
  const _RecentSearchRow({required this.entry, required this.onTap});

  final RecentSearchEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              Icon(
                Icons.place_outlined,
                color: AppColors.textMutedOf(context),
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  entry.query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textStrongOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entry.dateLabel,
                style: TextStyle(
                  color: AppColors.textMutedOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.north_east_rounded,
                color: AppColors.textMutedOf(context),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
