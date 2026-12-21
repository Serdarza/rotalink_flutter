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
import 'partner_deal_detail_screen.dart';

/// Keşfet ana hub'ı:
/// - **İş Birlikleri** (varsayılan): Kayan Kapak Vitrin, il/kategori filtresi,
///   anlaşmalı işletme fırsatları ve "İşletmeniz Burada Yer Alsın" başvurusu.
/// - **Kampanyalar**: Tek dokunuşla 155+ kurum kampanyası ekranını açar.
/// - **Rehberler**: Ücretsiz imkânlar, rotalar ve Son Eklenenler listesi.
class ExploreHubScreen extends StatefulWidget {
  const ExploreHubScreen({
    super.key,
    required this.onOpenCampaigns,
    required this.onOpenGuides,
    required this.onOpenGuide,
  });

  final VoidCallback onOpenCampaigns;
  final VoidCallback onOpenGuides;
  final ValueChanged<GuideItem> onOpenGuide;

  @override
  State<ExploreHubScreen> createState() => _ExploreHubScreenState();
}

enum _ExploreSubTab { partners, guides }

class _ExploreHubScreenState extends State<ExploreHubScreen> {
  late final Stream<List<Campaign>> _campaignsStream;
  final TextEditingController _searchCtrl = TextEditingController();

  _ExploreSubTab _activeTab = _ExploreSubTab.partners;
  String _selectedCity = '';
  PartnerCategory? _selectedCategory;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _campaignsStream = CampaignRepository.instance.watchCampaignsOrdered();
    GuideRepository.instance.ensureLocalDataReady();
    PartnerDealRepository.instance.ensureLocalDataReady();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

  Future<void> _onRefresh() async {
    await Future.wait([
      PartnerDealRepository.instance.refresh(),
      GuideRepository.instance.refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = AraUi.pageOf(context);
    final strong = AppColors.textStrongOf(context);

    final listenable = Listenable.merge([
      PartnerDealRepository.instance.revision,
      GuideRepository.instance.revision,
    ]);

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          child: StreamBuilder<List<Campaign>>(
            stream: _campaignsStream,
            initialData: CampaignRepository.instance.currentCampaigns,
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
                  final cities = _distinctCities(partnerDeals);
                  if (_selectedCity.isNotEmpty &&
                      !cities.contains(_selectedCity)) {
                    _selectedCity = '';
                  }

                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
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

                      // Üst 3'lü Renkli Sekme Çubuğu
                      _ExploreSegmentedTabs(
                        activeTab: _activeTab,
                        partnerCount: partnerDeals.length,
                        campaignCount: campaignCount,
                        guideCount: guides.length,
                        onSelectPartners: () =>
                            setState(() => _activeTab = _ExploreSubTab.partners),
                        onTapCampaigns: widget.onOpenCampaigns,
                        onSelectGuides: () =>
                            setState(() => _activeTab = _ExploreSubTab.guides),
                      ),
                      const SizedBox(height: 14),

                      if (_activeTab == _ExploreSubTab.partners)
                        ..._buildPartnersSection(
                          context,
                          allDeals: partnerDeals,
                          cities: cities,
                        )
                      else
                        ..._buildGuidesSection(
                          context,
                          guides: guides,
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
    final vitrinDeals = filtered.where((d) => d.vitrinMi).toList(growable: false);
    final standardDeals = filtered;

    return [
      if (allDeals.isNotEmpty) ...[
        // İl seçici + arama + Haritada Gör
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
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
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

      // Kategori çipleri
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
                  () => _selectedCategory = _selectedCategory == c ? null : c,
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
        onApplyTap: () => showPartnerApplySheet(context),
      ),
      const SizedBox(height: 16),

      if (standardDeals.isNotEmpty) ...[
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
              '${standardDeals.length} fırsat',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        for (final deal in standardDeals) ...[
          PartnerDealCard(
            deal: deal,
            onOpen: () => _openPartnerDeal(deal),
          ),
          const SizedBox(height: 10),
        ],
      ] else if (allDeals.isNotEmpty) ...[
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

  List<Widget> _buildGuidesSection(
    BuildContext context, {
    required List<GuideItem> guides,
  }) {
    final muted = AraUi.mutedTextOf(context);
    final recent = guides.take(4).toList(growable: false);

    return [
      _BigExploreCard(
        gradientColors: const [Color(0xFF047857), Color(0xFF0E7490)],
        icon: Icons.menu_book_rounded,
        title: 'Rehberler & Ücretsiz İmkânlar',
        subtitle:
            'Belediye ücretsiz hizmetleri, müze & tren tüyoları, mevsimlik gezi rehberleri.',
        badges: const [
          _HeroPill(
            text: 'Ücretsiz',
            bg: Colors.white,
            fg: Color(0xFF047857),
          ),
        ],
        footerLeft: '${guides.length} aktif rehber & imkân',
        footerAction: 'Rehberleri Aç →',
        onTap: widget.onOpenGuides,
      ),
      if (recent.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text(
          'SON EKLENENLER',
          style: TextStyle(
            color: muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 8),
        for (final guide in recent) ...[
          _RecentGuideTile(
            guide: guide,
            onTap: () => widget.onOpenGuide(guide),
          ),
          const SizedBox(height: 8),
        ],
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
    required this.onSelectPartners,
    required this.onTapCampaigns,
    required this.onSelectGuides,
  });

  final _ExploreSubTab activeTab;
  final int partnerCount;
  final int campaignCount;
  final int guideCount;
  final VoidCallback onSelectPartners;
  final VoidCallback onTapCampaigns;
  final VoidCallback onSelectGuides;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SegmentPill(
            label: 'Fırsatlar',
            count: partnerCount,
            fillColor: const Color(0xFF0E7490),
            selected: activeTab == _ExploreSubTab.partners,
            onTap: onSelectPartners,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: _SegmentPill(
            label: 'Kampanyalar',
            count: campaignCount,
            fillColor: const Color(0xFFEA580C),
            selected: false,
            onTap: onTapCampaigns,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: _SegmentPill(
            label: 'Rehberler',
            count: guideCount,
            fillColor: const Color(0xFF047857),
            selected: activeTab == _ExploreSubTab.guides,
            onTap: onSelectGuides,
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
    final bg = selected ? fillColor : fillColor.withValues(alpha: 0.84);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: fillColor.withValues(alpha: 0.28),
                  blurRadius: 8,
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
            child: FittedBox(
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
                      color: Colors.white.withValues(alpha: 0.24),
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

class _BigExploreCard extends StatelessWidget {
  const _BigExploreCard({
    required this.gradientColors,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badges,
    required this.footerLeft,
    required this.footerAction,
    required this.onTap,
  });

  final List<Color> gradientColors;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> badges;
  final String footerLeft;
  final String footerAction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  const Spacer(),
                  ...badges,
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        footerLeft,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      footerAction,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _RecentGuideTile extends StatelessWidget {
  const _RecentGuideTile({required this.guide, required this.onTap});

  final GuideItem guide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = guide.kategori;
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final subtitle = guide.bagliIller.isNotEmpty
        ? '${guide.effectiveBadge} · ${guide.bagliIller.take(3).join(', ')}'
        : guide.effectiveBadge;

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cat.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(cat.icon, color: cat.accentColor, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guide.baslik,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: strong,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Aç →',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
