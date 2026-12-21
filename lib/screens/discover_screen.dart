import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/campaign_filter_prefs.dart';
import '../data/campaign_repository.dart';
import '../l10n/app_strings.dart';
import '../models/campaign.dart';
import '../models/campaign_insights.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../theme/system_ui.dart';
import '../widgets/campaign_smart_icon.dart';
import 'campaign_detail_screen.dart';

/// Kotlin [DiscoverActivity] + [DiscoverComposeScreen].
class DiscoverScreen extends StatefulWidget {
  DiscoverScreen({
    super.key,
    CampaignRepository? repository,
    this.embeddedInShell = false,
    this.showBackButton = true,
    this.hideTopTitle = false,
  }) : repository = repository ?? CampaignRepository();

  final CampaignRepository repository;

  /// [RotalinkMainShell] içinde — alt menü dışarıda kalır.
  final bool embeddedInShell;

  /// Alt menü sekmesinden açıldığında geri oku gizlenir.
  final bool showBackButton;

  /// [ExploreHubScreen] içinde gömülüyken üstteki ikinci "Keşfet" başlığını gizler.
  final bool hideTopTitle;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _search = TextEditingController();
  final ValueNotifier<String> _debouncedFilter = ValueNotifier<String>('');
  final ValueNotifier<int> _discoverBodyTick = ValueNotifier<int>(0);
  final ValueNotifier<CampaignAudience?> _audience =
      ValueNotifier<CampaignAudience?>(null);
  Timer? _searchDebounce;
  StreamSubscription<List<Campaign>>? _campaignSub;

  List<Campaign> _allCampaigns = const [];
  String? _loadError;
  bool _streamWaiting = true;

  void _onSearchTextChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _debouncedFilter.value = _search.text.trim();
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(RotalinkSystemUi.applyEdgeToEdge());
    unawaited(
      CampaignFilterPrefs.getAudience().then((a) {
        if (mounted && a != null) _audience.value = a;
      }),
    );
    if (widget.repository.isReady) {
      _allCampaigns = widget.repository.currentCampaigns;
      _streamWaiting = false;
    }
    _search.addListener(_onSearchTextChanged);
    _campaignSub = widget.repository.watchCampaignsOrdered().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _allCampaigns = list;
          _loadError = null;
          _streamWaiting = false;
        });
        _discoverBodyTick.value++;
      },
      onError: (Object? _, StackTrace? stackTrace) {
        if (!mounted) return;
        setState(() {
          _loadError = 'Kampanyalar yüklenemedi.';
          _allCampaigns = const [];
          _streamWaiting = false;
        });
        _discoverBodyTick.value++;
      },
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _debouncedFilter.dispose();
    _discoverBodyTick.dispose();
    _audience.dispose();
    _campaignSub?.cancel();
    _search.removeListener(_onSearchTextChanged);
    _search.dispose();
    super.dispose();
  }

  List<Campaign> _filtered(
    List<Campaign> all,
    String query,
    CampaignAudience? audience,
  ) {
    final q = foldTr(query);
    return all.where((c) {
      if (c.isRotalinkPromotion) return false;
      if (audience != null && !CampaignInsights.of(c).matches(audience)) {
        return false;
      }
      if (q.isEmpty) return true;
      return foldTr(c.title).contains(q) ||
          foldTr(c.organization).contains(q) ||
          foldTr(c.summary).contains(q) ||
          c.tags.any((t) => foldTr(t).contains(q));
    }).toList();
  }

  void _selectAudience(CampaignAudience? a) {
    if (_audience.value == a) return;
    _audience.value = a;
    unawaited(CampaignFilterPrefs.setAudience(a));
  }

  String _emptyMessage({
    required bool overlayLoading,
    required List<Campaign> all,
    required List<Campaign> filtered,
    required CampaignAudience? audience,
    required String query,
  }) {
    if (_loadError != null) return _loadError!;
    if (overlayLoading) return '';
    if (filtered.isNotEmpty) return '';
    if (all.isEmpty) return 'Henüz kampanya yok.';
    if (audience != null && query.isEmpty) {
      return '${audience.label} için şu an kampanya bulunmuyor.\n'
          'Yeni kampanyalar her gün otomatik eklenir.';
    }
    return 'Aramana uygun kampanya bulunamadı.';
  }

  bool _overlayLoading() => _streamWaiting && _loadError == null;

  Widget _buildBody({
    required BuildContext context,
    required bool overlay,
    required List<Campaign> campaigns,
    required String emptyMsg,
    required CampaignAudience? audience,
  }) {
    if (overlay) {
      return const _DiscoverLoadingBody();
    }
    if (campaigns.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            emptyMsg,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: AppColors.primary),
          ),
        ),
      );
    }
    final ime = MediaQuery.viewInsetsOf(context).bottom;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: widget.repository.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(0, 8, 0, 8 + ime),
        itemCount: campaigns.length,
        itemBuilder: (context, index) {
          final c = campaigns[index];
          return _CampaignDiscoverCard(
            campaign: c,
            audience: audience ?? CampaignInsights.of(c).primaryAudience,
            onOpenDetail: () {
              Navigator.of(context, rootNavigator: false).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => CampaignDetailScreen(campaign: c),
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: RotalinkSystemUi.forBrightness(Theme.of(context).brightness),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AraUi.pageOf(context),
        // Üst şerit status bar’a taşsın; alt gest / üç tuş hep üstte kalsın (viewPadding klavyede de doğru).
        body: SafeArea(
          top: false,
          bottom: !widget.embeddedInShell,
          child: Padding(
            padding: widget.embeddedInShell
                ? EdgeInsets.zero
                : EdgeInsets.only(
                    bottom: MediaQuery.viewPaddingOf(context).bottom,
                  ),
            child: Column(
              children: [
                _DiscoverHeader(
                  searchController: _search,
                  showBackButton: widget.showBackButton,
                  hideTopTitle: widget.hideTopTitle,
                  onBack: () => Navigator.of(context).pop(),
                ),
                AnimatedBuilder(
                  animation: Listenable.merge([_audience, _discoverBodyTick]),
                  builder: (context, _) => _AudienceFilterBar(
                    campaigns: _loadError != null ? const [] : _allCampaigns,
                    selected: _audience.value,
                    onSelected: _selectAudience,
                  ),
                ),
                _DisclaimerBanner(),
                Expanded(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _debouncedFilter,
                      _discoverBodyTick,
                      _audience,
                    ]),
                    builder: (context, _) {
                      final filterQuery = _debouncedFilter.value;
                      final audience = _audience.value;
                      final filtered = _loadError != null
                          ? const <Campaign>[]
                          : _filtered(_allCampaigns, filterQuery, audience);
                      final overlay = _overlayLoading();
                      final emptyMsg = _emptyMessage(
                        overlayLoading: overlay,
                        all: _allCampaigns,
                        filtered: filtered,
                        audience: audience,
                        query: filterQuery,
                      );
                      return _buildBody(
                        context: context,
                        overlay: overlay,
                        campaigns: filtered,
                        emptyMsg: emptyMsg,
                        audience: audience,
                      );
                    },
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

/// Kamu personeli grubu seçimi: tek dokunuşla filtre, her grupta kampanya sayısı.
class _AudienceFilterBar extends StatelessWidget {
  const _AudienceFilterBar({
    required this.campaigns,
    required this.selected,
    required this.onSelected,
  });

  final List<Campaign> campaigns;
  final CampaignAudience? selected;
  final ValueChanged<CampaignAudience?> onSelected;

  @override
  Widget build(BuildContext context) {
    final visibleCampaigns =
        campaigns.where((c) => !c.isRotalinkPromotion).toList();
    if (visibleCampaigns.isEmpty) return const SizedBox(height: 8);
    final counts = <CampaignAudience, int>{
      for (final a in CampaignAudience.values)
        a: visibleCampaigns
            .where((c) => CampaignInsights.of(c).matches(a))
            .length,
    };
    // "Tüm Kamu" yalnızca genel kampanyaları sayar; diğer gruplara da dahil oldukları için
    // kendi sayısı gruba özel olanlardan küçük olabilir.
    final visible = CampaignAudience.values
        .where((a) => (counts[a] ?? 0) > 0 || a == selected)
        .toList();

    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        children: [
          _AudienceChip(
            label: 'Tümü',
            icon: Icons.apps_rounded,
            count: visibleCampaigns.length,
            color: AppColors.primary,
            selected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final a in visible)
            _AudienceChip(
              label: a.label,
              icon: a.icon,
              count: counts[a] ?? 0,
              color: a.color,
              selected: selected == a,
              onTap: () => onSelected(selected == a ? null : a),
            ),
        ],
      ),
    );
  }
}

class _AudienceChip extends StatelessWidget {
  const _AudienceChip({
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final accent = dark ? Color.lerp(color, Colors.white, 0.22)! : color;
    final fg = selected ? Colors.white : accent;
    final bg = selected
        ? accent
        : Color.alphaBlend(
            accent.withValues(alpha: dark ? 0.22 : 0.12),
            AppColors.surfaceOf(context),
          );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: '$label, $count kampanya',
        child: Material(
          color: bg,
          shape: StadiumBorder(
            side: BorderSide(
              color: accent.withValues(alpha: selected ? 1 : 0.35),
            ),
          ),
          elevation: selected ? 1 : 0,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.22)
                          : accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: fg,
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

class _DisclaimerBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return Container(
      width: double.infinity,
      color: dark ? const Color(0xFF3A2C14) : const Color(0xFFFFF8E1),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 15,
            color: dark ? const Color(0xFFFFCC80) : const Color(0xFFE65100),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Kampanyalar bağımsız kaynaklardan derlenmektedir. '
              'Rotalink hiçbir devlet kuruluşunu temsil etmemektedir.',
              style: TextStyle(
                fontSize: 11,
                color: dark ? const Color(0xFFFFE0B2) : const Color(0xFF5D4037),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({
    required this.searchController,
    required this.onBack,
    this.showBackButton = true,
    this.hideTopTitle = false,
  });

  final TextEditingController searchController;
  final VoidCallback onBack;
  final bool showBackButton;
  final bool hideTopTitle;

  @override
  Widget build(BuildContext context) {
    if (hideTopTitle) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.surfaceOf(context),
          border: Border(
            bottom: BorderSide(color: AppColors.borderOf(context)),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
        child: _DiscoverSearchField(controller: searchController),
      );
    }
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      elevation: 0,
      color: AppColors.surfaceOf(context),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.surfaceOf(context),
          border: Border(
            bottom: BorderSide(color: AppColors.borderOf(context)),
          ),
        ),
        padding: EdgeInsets.fromLTRB(4, top + 4, 4, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (showBackButton)
                  IconButton(
                    onPressed: onBack,
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: AppColors.textStrongOf(context),
                    ),
                    tooltip: 'Geri',
                  ),
                Text(
                  AppStrings.bottomDiscover,
                  style: TextStyle(
                    color: AppColors.textStrongOf(context),
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _DiscoverSearchField(controller: searchController),
          ],
        ),
      ),
    );
  }
}

/// Keşfet arama satırı. Ekranın en üstünde durur; klavye payı eklenmez
/// (eklenirse üst şerit uzar ve kampanya listesi aşağı kayar).
class _DiscoverSearchField extends StatelessWidget {
  const _DiscoverSearchField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: controller,
          style: TextStyle(color: AppColors.textStrongOf(context)),
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppColors.primary,
            ),
            hintText: AppStrings.discoverSearchHint,
            hintStyle: TextStyle(color: AppColors.textMutedOf(context)),
            filled: true,
            fillColor: AppColors.canvasOf(context),
            border: OutlineInputBorder(
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide(color: AppColors.borderOf(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: const BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide(color: AppColors.borderOf(context)),
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide(color: AppColors.primary, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverLoadingBody extends StatelessWidget {
  const _DiscoverLoadingBody();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            AppStrings.discoverLoadingTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            AppStrings.discoverLoadingSubtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textMutedOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// İndirim oranı, yeni eklenme ve bitiş tarihi rozetleri (yalnızca metinde varsa).
class _CampaignBadges extends StatelessWidget {
  const _CampaignBadges({required this.insights});

  final CampaignInsights insights;

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final dark = AppColors.isDark(context);
    final pct = insights.maxDiscountPercent;
    final left = insights.daysLeft(now);
    final badges = <Widget>[
      if (insights.isFree)
        _Badge(
          text: 'Ücretsiz',
          icon: Icons.verified_outlined,
          fg: dark ? const Color(0xFF6EE7B7) : const Color(0xFF0F766E),
          bg: dark
              ? const Color(0xFF10B981).withValues(alpha: 0.22)
              : const Color(0xFFE0F2F1),
        ),
      if (pct != null)
        _Badge(
          text: '%$pct indirim',
          icon: Icons.local_offer_outlined,
          fg: dark ? const Color(0xFF86EFAC) : const Color(0xFF1B5E20),
          bg: dark
              ? const Color(0xFF22C55E).withValues(alpha: 0.20)
              : const Color(0xFFE8F5E9),
        ),
      if (insights.isNew(now))
        _Badge(
          text: 'Yeni',
          icon: Icons.fiber_new_outlined,
          fg: dark ? const Color(0xFF93C5FD) : const Color(0xFF0D47A1),
          bg: dark
              ? const Color(0xFF3B82F6).withValues(alpha: 0.22)
              : const Color(0xFFE3F2FD),
        ),
      if (left != null && left >= 0)
        left == 0
            ? _Badge(
                text: 'Bugün son gün',
                icon: Icons.timer_outlined,
                fg: dark ? const Color(0xFFFCA5A5) : const Color(0xFFB71C1C),
                bg: dark
                    ? const Color(0xFFEF4444).withValues(alpha: 0.22)
                    : const Color(0xFFFFEBEE),
              )
            : left <= 7
            ? _Badge(
                text: 'Son $left gün',
                icon: Icons.timer_outlined,
                fg: dark ? const Color(0xFFFDBA74) : const Color(0xFFE65100),
                bg: dark
                    ? const Color(0xFFF97316).withValues(alpha: 0.22)
                    : const Color(0xFFFFF3E0),
              )
            : _Badge(
                text: 'Son gün ${_date(insights.endDate!)}',
                icon: Icons.event_outlined,
                fg: dark ? const Color(0xFFCBD5E1) : const Color(0xFF546E7A),
                bg: dark
                    ? const Color(0xFF64748B).withValues(alpha: 0.24)
                    : const Color(0xFFF1F4F6),
              ),
    ];
    if (badges.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 6, runSpacing: 6, children: badges),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.icon,
    required this.fg,
    required this.bg,
  });

  final String text;
  final IconData icon;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _CampaignDiscoverCard extends StatelessWidget {
  const _CampaignDiscoverCard({
    required this.campaign,
    required this.audience,
    required this.onOpenDetail,
  });

  final Campaign campaign;
  final CampaignAudience audience;
  final VoidCallback onOpenDetail;

  Future<void> _shareCampaign() async {
    final buf = StringBuffer()..writeln(campaign.title);
    if (campaign.organization.trim().isNotEmpty) {
      buf.writeln('Kurum: ${campaign.organization.trim()}');
    }
    if ((campaign.linkUrl ?? '').trim().isNotEmpty) {
      buf.writeln(campaign.linkUrl!.trim());
    }
    buf
      ..writeln()
      ..writeln('Rotalink Kampanyalar');
    await Share.share(buf.toString().trim(), subject: campaign.title);
  }

  static String _formatDate(DateTime d) {
    final l = d.toLocal();
    return '${l.day.toString().padLeft(2, '0')}.${l.month.toString().padLeft(2, '0')}.${l.year}';
  }

  @override
  Widget build(BuildContext context) {
    final title = campaign.title;
    final summary = campaign.summary.trim();
    final insights = CampaignInsights.of(campaign);
    final org = campaign.organization.trim();
    final showOrg = org.isNotEmpty && foldTr(org) != foldTr(audience.label);
    final metaLine = showOrg ? '${audience.label} · $org' : audience.label;
    final visibleTags = campaign.tags
        .where((t) {
          final clean = t.trim();
          if (clean.isEmpty) return false;
          if (insights.isFree && foldTr(clean) == 'ucretsiz') return false;
          return true;
        })
        .take(3)
        .toList(growable: false);
    final icon = campaignSmartIconData(title, summary);
    final dark = AppColors.isDark(context);
    final tint = dark
        ? Color.lerp(audience.color, Colors.white, 0.18)!
        : audience.color;
    final cardBg = Color.alphaBlend(
      tint.withValues(alpha: dark ? 0.20 : 0.10),
      AppColors.surfaceOf(context),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onOpenDetail,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tint.withValues(alpha: 0.22)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tint,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      _CampaignBadges(insights: insights),
                      if (summary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (visibleTags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: visibleTags
                              .map(
                                (t) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceOf(
                                      context,
                                    ).withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.borderOf(context),
                                    ),
                                  ),
                                  child: Text(
                                    t.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMutedOf(context),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (campaign.createdAt != null)
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 13,
                                    color: AppColors.textMutedOf(context),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      _formatDate(campaign.createdAt!),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textMutedOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            const Spacer(),
                          Tooltip(
                            message: 'Paylaş',
                            child: InkWell(
                              onTap: () => unawaited(_shareCampaign()),
                              borderRadius: BorderRadius.circular(20),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  Icons.share_rounded,
                                  size: 17,
                                  color: AppColors.textMutedOf(context),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE65100),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  AppStrings.campaignDetailCta,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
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
