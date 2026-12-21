import 'dart:async';

import 'package:flutter/material.dart';

import '../data/campaign_repository.dart';
import '../data/guide_repository.dart';
import '../data/partner_deal_repository.dart';
import '../models/campaign.dart';
import '../models/guide_item.dart';
import '../models/partner_deal.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/search_normalize.dart';
import '../widgets/partner_apply_sheet.dart';
import '../widgets/partner_deal_card.dart';
import '../widgets/partner_vitrin_carousel.dart';
import 'discover_screen.dart';
import 'guides_hub_screen.dart';
import 'partner_deal_detail_screen.dart';

enum ExploreSubTab { partners, campaigns, guides }

/// Keşfet birleşik 3 sekmeli ana hub'ı:
/// - **Fırsatlar**: Kayan Kapak Vitrin, il/kategori filtresi, anlaşmalı fırsatlar.
/// - **Kampanyalar**: Aynı üst sekme altında tek dokunuşla tüm kurum kampanyaları.
/// - **Rehberler**: Aynı üst sekme altında tek dokunuşla tüm ücretsiz rehberler.
class ExploreHubScreen extends StatefulWidget {
  const ExploreHubScreen({
    super.key,
    this.onOpenCampaigns,
    this.onOpenGuides,
    required this.onOpenGuide,
    this.onOpenSuggestion,
    this.campaignRepository,
    this.initialTab = ExploreSubTab.partners,
  });

  final VoidCallback? onOpenCampaigns;
  final VoidCallback? onOpenGuides;
  final ValueChanged<GuideItem> onOpenGuide;
  final VoidCallback? onOpenSuggestion;
  final CampaignRepository? campaignRepository;
  final ExploreSubTab initialTab;

  /// [RotalinkMainShell] geri tuşu basıldığında alt sekmelerden önce Fırsatlar'a döner.
  static bool Function()? tryConsumeBack;

  @override
  State<ExploreHubScreen> createState() => _ExploreHubScreenState();
}

class _ExploreHubScreenState extends State<ExploreHubScreen> {
  late final CampaignRepository _campaignRepo;
  late final Stream<List<Campaign>> _campaignsStream;
  final TextEditingController _searchCtrl = TextEditingController();

  late ExploreSubTab _activeTab;
  String _selectedCity = '';
  PartnerCategory? _selectedCategory;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _campaignRepo = widget.campaignRepository ?? CampaignRepository.instance;
    _campaignsStream = _campaignRepo.watchCampaignsOrdered();
    GuideRepository.instance.ensureLocalDataReady();
    PartnerDealRepository.instance.ensureLocalDataReady();
    ExploreHubScreen.tryConsumeBack = _handleBack;
  }

  @override
  void dispose() {
    if (ExploreHubScreen.tryConsumeBack == _handleBack) {
      ExploreHubScreen.tryConsumeBack = null;
    }
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _handleBack() {
    if (!mounted || _activeTab == ExploreSubTab.partners) return false;
    setState(() => _activeTab = ExploreSubTab.partners);
    return true;
  }

  void _openPartnerDeal(PartnerDeal deal) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerDealDetailScreen(deal: deal),
      ),
    );
  }

  List<String> _distinctCities(List<PartnerDeal> deals) {
    final set = <String>{};
    for (final d in deals) {
      if (d.il.isNotEmpty) set.add(d.il);
    }
    final list = set.toList()..sort();
    return list;
  }

  List<PartnerDeal> _applyFilters(List<PartnerDeal> deals) {
    final nq = normalizeForSearch(_query);
    return deals.where((d) {
      if (_selectedCity.isNotEmpty && d.il != _selectedCity) return false;
      if (_selectedCategory != null && d.kategori != _selectedCategory) {
        return false;
      }
      if (nq.isNotEmpty) {
        final hay = normalizeForSearch(
          '${d.isletmeAdi} ${d.il} ${d.ilce} ${d.indirimBaslik} ${d.aciklama} ${d.kategori.label}',
        );
        if (!hay.contains(nq)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> _pickCity(List<String> cities) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final strong = AppColors.textStrongOf(ctx);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                child: Text(
                  'İl Seçin',
                  style: TextStyle(
                    color: strong,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.public_rounded),
                      title: const Text('Tüm İller'),
                      selected: _selectedCity.isEmpty,
                      onTap: () => Navigator.of(ctx).pop(''),
                    ),
                    for (final c in cities)
                      ListTile(
                        leading: const Icon(Icons.location_on_outlined),
                        title: Text(c),
                        selected: _selectedCity == c,
                        onTap: () => Navigator.of(ctx).pop(c),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedCity = picked);
    }
  }

  Future<void> _onRefreshPartners() async {
    await PartnerDealRepository.instance.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = AraUi.pageOf(context);
    final strong = AppColors.textStrongOf(context);

    final listenable = Listenable.merge([
      PartnerDealRepository.instance.revision,
      PartnerDealRepository.instance.initialLoading,
      GuideRepository.instance.revision,
    ]);

    return PopScope(
      canPop: _activeTab == ExploreSubTab.partners,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeTab != ExploreSubTab.partners) {
          setState(() => _activeTab = ExploreSubTab.partners);
        }
      },
      child: Scaffold(
        backgroundColor: pageBg,
        body: SafeArea(
          bottom: false,
          child: StreamBuilder<List<Campaign>>(
            stream: _campaignsStream,
            initialData: _campaignRepo.currentCampaigns,
            builder: (context, campSnap) {
              final campaignCount = (campSnap.data ?? const [])
                  .where((c) => !c.isRotalinkPromotion)
                  .length;
              return ListenableBuilder(
                listenable: listenable,
                builder: (context, _) {
                  final guides = GuideRepository.instance.activeGuides();
                  final partnerDeals =
                      PartnerDealRepository.instance.activeDeals();
                  final isInitialLoading =
                      PartnerDealRepository.instance.initialLoading.value;
                  final cities = _distinctCities(partnerDeals);
                  if (_selectedCity.isNotEmpty &&
                      !cities.contains(_selectedCity)) {
                    _selectedCity = '';
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Keşfet',
                              style: TextStyle(
                                color: strong,
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _ExploreSegmentedTabs(
                              activeTab: _activeTab,
                              partnerCount: partnerDeals.length,
                              campaignCount: campaignCount,
                              guideCount: guides.length,
                              onSelectTab: (t) =>
                                  setState(() => _activeTab = t),
                            ),
                          ],
                        ),
                      ),
                      if (isInitialLoading &&
                          _activeTab == ExploreSubTab.partners)
                        const LinearProgressIndicator(minHeight: 2),
                      Expanded(
                        child: IndexedStack(
                          index: _activeTab.index,
                          children: [
                            RefreshIndicator(
                              color: AppColors.primary,
                              onRefresh: _onRefreshPartners,
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  4,
                                  16,
                                  28,
                                ),
                                children: _buildPartnersSection(
                                  context,
                                  allDeals: partnerDeals,
                                  cities: cities,
                                ),
                              ),
                            ),
                            DiscoverScreen(
                              repository: _campaignRepo,
                              embeddedInShell: true,
                              showBackButton: false,
                              hideTopTitle: true,
                            ),
                            GuidesHubScreen(
                              embeddedInHub: true,
                              onSelectGuide: widget.onOpenGuide,
                              onOpenSuggestion: widget.onOpenSuggestion,
                            ),
                          ],
                        ),
                      ),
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

  List<Widget> _buildPartnersSection(
    BuildContext context, {
    required List<PartnerDeal> allDeals,
    required List<String> cities,
  }) {
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);

    final filtered = _applyFilters(allDeals);
    final vitrinDeals =
        filtered.where((d) => d.vitrinMi).toList(growable: false);
    final nonVitrinDeals =
        filtered.where((d) => !d.vitrinMi).toList(growable: false);
    // Az sayıda ilan varken vitrindeki aynı kartın hemen 1 cm altında tekrar
    // etmesini önler; listede başka fırsatlar da varsa "İlk 3 Sabit" (`listeSabitMi`)
    // olan vitrin ilanları listenin en üstünde sabit görünür.
    final listDeals = filtered
        .where(
          (d) => !d.vitrinMi || (d.listeSabitMi && nonVitrinDeals.isNotEmpty),
        )
        .toList(growable: false);

    return [
      if (allDeals.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: cities.isEmpty ? null : () => _pickCity(cities),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        _selectedCity.isEmpty ? 'Tüm İller' : _selectedCity,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: strong,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (cities.isNotEmpty) ...[
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: muted,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (filtered.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => showPartnerDealsMapSheet(
                  context,
                  deals: filtered,
                  onOpenDeal: _openPartnerDeal,
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: surface,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.map_outlined, size: 16),
                label: const Text(
                  'Haritada Gör',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Tesis, otel, termal, kayak veya restoran ara…',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Temizle',
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
            filled: true,
            fillColor: surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: border),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _PartnerCatChip(
                label: 'Tümü',
                icon: Icons.local_fire_department_rounded,
                selected: _selectedCategory == null,
                onTap: () => setState(() => _selectedCategory = null),
              ),
              for (final c in PartnerCategory.values) ...[
                const SizedBox(width: 7),
                _PartnerCatChip(
                  label: c.shortLabel,
                  icon: c.icon,
                  selected: _selectedCategory == c,
                  onTap: () => setState(
                    () =>
                        _selectedCategory = _selectedCategory == c ? null : c,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],

      // Her zaman görünen Sarı Vitrin Başvuru + Vitrin Fırsatları Carousel
      Row(
        children: [
          Expanded(
            child: Text(
              'Öne Çıkan Vitrin Fırsatları',
              style: TextStyle(
                color: strong,
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (vitrinDeals.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              '${vitrinDeals.length} vitrin',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 9),
      PartnerVitrinCarousel(
        deals: vitrinDeals,
        onOpenDeal: _openPartnerDeal,
        onApplyTap: () =>
            showPartnerApplySheet(context, initialCity: _selectedCity),
      ),
      const SizedBox(height: 16),

      if (listDeals.isNotEmpty) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                _selectedCity.isEmpty
                    ? 'Anlaşmalı İşletme Fırsatları'
                    : '$_selectedCity Fırsatları',
                style: TextStyle(
                  color: strong,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${listDeals.length} fırsat',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        for (final deal in listDeals) ...[
          PartnerDealCard(
            deal: deal,
            onOpen: () => _openPartnerDeal(deal),
          ),
          const SizedBox(height: 10),
        ],
      ] else if (allDeals.isNotEmpty && filtered.isEmpty) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              Text(
                'Seçilen filtreye uygun fırsat bulunamadı.',
                style: TextStyle(
                  color: strong,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() {
                    _query = '';
                    _selectedCity = '';
                    _selectedCategory = null;
                  });
                },
                child: const Text('Filtreleri Sıfırla'),
              ),
            ],
          ),
        ),
      ],
    ];
  }
}

class _ExploreSegmentedTabs extends StatelessWidget {
  const _ExploreSegmentedTabs({
    required this.activeTab,
    required this.partnerCount,
    required this.campaignCount,
    required this.guideCount,
    required this.onSelectTab,
  });

  final ExploreSubTab activeTab;
  final int partnerCount;
  final int campaignCount;
  final int guideCount;
  final ValueChanged<ExploreSubTab> onSelectTab;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SegmentPill(
            label: 'Fırsatlar',
            count: partnerCount,
            fillColor: const Color(0xFF0E7490),
            selected: activeTab == ExploreSubTab.partners,
            onTap: () => onSelectTab(ExploreSubTab.partners),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: _SegmentPill(
            label: 'Kampanyalar',
            count: campaignCount,
            fillColor: const Color(0xFFEA580C),
            selected: activeTab == ExploreSubTab.campaigns,
            onTap: () => onSelectTab(ExploreSubTab.campaigns),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: _SegmentPill(
            label: 'Rehberler',
            count: guideCount,
            fillColor: const Color(0xFF047857),
            selected: activeTab == ExploreSubTab.guides,
            onTap: () => onSelectTab(ExploreSubTab.guides),
          ),
        ),
      ],
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.label,
    required this.count,
    required this.fillColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color fillColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? fillColor : fillColor.withValues(alpha: 0.72);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: fillColor.withValues(alpha: 0.32),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: selected ? 0.28 : 0.2,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: selected ? 20 : 0,
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PartnerCatChip extends StatelessWidget {
  const _PartnerCatChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AraUi.activeFill : AraUi.inactiveFillOf(context),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: selected
                ? null
                : Border.all(color: AraUi.inactiveBorderOf(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected
                    ? AraUi.activeForeground
                    : AraUi.inactiveForegroundOf(context),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? AraUi.activeForeground
                      : AraUi.inactiveForegroundOf(context),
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
