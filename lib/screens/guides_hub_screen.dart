import 'package:flutter/material.dart';

import '../data/firebase_rota_repository.dart';
import '../data/guide_engagement_store.dart';
import '../data/guide_repository.dart';
import '../models/guide_item.dart';
import '../services/view_counter_service.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/search_normalize.dart';
import '../widgets/view_count_label.dart';
import 'guide_detail_screen.dart' show GuideDetailScreen;

/// Kategori ve il filtreli "Rehberler & Ücretsiz İmkânlar" merkezi.
class GuidesHubScreen extends StatefulWidget {
  const GuidesHubScreen({
    super.key,
    this.repository,
    this.onOpenProvince,
    this.onOpenSuggestion,
    this.onSelectGuide,
    this.embeddedInHub = false,
  });

  final FirebaseRotaRepository? repository;
  final ValueChanged<String>? onOpenProvince;
  final VoidCallback? onOpenSuggestion;
  final ValueChanged<GuideItem>? onSelectGuide;
  final bool embeddedInHub;

  @override
  State<GuidesHubScreen> createState() => _GuidesHubScreenState();
}

class _GuidesHubScreenState extends State<GuidesHubScreen> {
  GuideCategory? _selectedCategory;
  bool _onlySaved = false;
  String? _selectedIl;

  @override
  void initState() {
    super.initState();
    GuideRepository.instance.ensureLocalDataReady();
    GuideEngagementStore.instance.ensureLoaded();
  }

  List<String> _distinctProvinces(List<GuideItem> guides) {
    final seen = <String, String>{};
    for (final g in guides) {
      for (final il in g.bagliIller) {
        final key = normalizeForSearch(il);
        if (key.isNotEmpty) seen.putIfAbsent(key, () => il.trim());
      }
    }
    final list = seen.values.toList()..sort();
    return list;
  }

  List<GuideItem> _filtered(List<GuideItem> all) {
    final ilKey = _selectedIl == null ? '' : normalizeForSearch(_selectedIl!);
    return all.where((g) {
      if (_onlySaved && !GuideEngagementStore.instance.isSaved(g.id)) {
        return false;
      }
      if (_selectedCategory != null && g.kategori != _selectedCategory) {
        return false;
      }
      if (ilKey.isNotEmpty &&
          !g.bagliIller.any((il) => normalizeForSearch(il) == ilKey)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  void _openDetail(GuideItem guide) {
    if (widget.onSelectGuide != null) {
      widget.onSelectGuide!(guide);
      return;
    }
    final repo = widget.repository;
    if (repo == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GuideDetailScreen(
          guide: guide,
          repository: repo,
          onOpenProvince: widget.onOpenProvince ?? (_) {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenable = Listenable.merge([
      GuideRepository.instance.revision,
      GuideEngagementStore.instance.savedIds,
      GuideEngagementStore.instance.likedIds,
    ]);

    final content = ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final allGuides = GuideRepository.instance.activeGuides();
        final provinces = _distinctProvinces(allGuides);
        final selectedIlValid =
            _selectedIl != null && provinces.contains(_selectedIl);
        final activeIl = selectedIlValid ? _selectedIl : null;
        final items = _filtered(allGuides);

        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => GuideRepository.instance.refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              _FilterBar(
                selectedCategory: _selectedCategory,
                onlySaved: _onlySaved,
                provinces: provinces,
                selectedIl: activeIl,
                onCategoryChanged: (cat) => setState(() {
                  _selectedCategory = cat;
                  _onlySaved = false;
                }),
                onSavedToggled: () => setState(() {
                  _onlySaved = !_onlySaved;
                  if (_onlySaved) _selectedCategory = null;
                }),
                onProvinceChanged: (il) => setState(() => _selectedIl = il),
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                _EmptyState(
                  hasFilter:
                      _selectedCategory != null ||
                      _onlySaved ||
                      activeIl != null,
                  onReset: () => setState(() {
                    _selectedCategory = null;
                    _onlySaved = false;
                    _selectedIl = null;
                  }),
                )
              else
                for (final guide in items) ...[
                  _HubGuideCard(
                    guide: guide,
                    saved: GuideEngagementStore.instance.isSaved(guide.id),
                    liked: GuideEngagementStore.instance.isLiked(guide.id),
                    onTap: () => _openDetail(guide),
                  ),
                  const SizedBox(height: 12),
                ],
              if (widget.onOpenSuggestion != null) ...[
                const SizedBox(height: 6),
                _CommunitySuggestCard(onTap: widget.onOpenSuggestion!),
              ],
            ],
          ),
        );
      },
    );

    if (widget.embeddedInHub) {
      return ColoredBox(
        color: AraUi.pageOf(context),
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: AraUi.pageOf(context),
      appBar: AppBar(
        title: const Text('Rehberler & Ücretsizler'),
        backgroundColor: AppColors.surfaceOf(context),
        foregroundColor: AppColors.textStrongOf(context),
        elevation: 0,
      ),
      body: content,
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selectedCategory,
    required this.onlySaved,
    required this.provinces,
    required this.selectedIl,
    required this.onCategoryChanged,
    required this.onSavedToggled,
    required this.onProvinceChanged,
  });

  final GuideCategory? selectedCategory;
  final bool onlySaved;
  final List<String> provinces;
  final String? selectedIl;
  final ValueChanged<GuideCategory?> onCategoryChanged;
  final VoidCallback onSavedToggled;
  final ValueChanged<String?> onProvinceChanged;

  @override
  Widget build(BuildContext context) {
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChipPill(
                label: 'Tümü',
                selected: selectedCategory == null && !onlySaved,
                onTap: () => onCategoryChanged(null),
              ),
              const SizedBox(width: 8),
              for (final cat in [
                GuideCategory.rota,
                GuideCategory.belediye,
                GuideCategory.kamu,
                GuideCategory.ipucu,
              ]) ...[
                _FilterChipPill(
                  label: cat.label,
                  selected: selectedCategory == cat && !onlySaved,
                  onTap: () => onCategoryChanged(cat),
                ),
                const SizedBox(width: 8),
              ],
              _FilterChipPill(
                label: 'Kayıtlı',
                selected: onlySaved,
                icon: Icons.bookmark_rounded,
                onTap: onSavedToggled,
              ),
            ],
          ),
        ),
        if (provinces.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: selectedIl,
                isExpanded: true,
                dropdownColor: surface,
                iconEnabledColor: strong,
                style: TextStyle(
                  color: strong,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                hint: Text(
                  'İl seçin (Tümü)',
                  style: TextStyle(color: AraUi.mutedTextOf(context)),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Tüm İller (${provinces.length})'),
                  ),
                  for (final il in provinces)
                    DropdownMenuItem<String?>(value: il, child: Text(il)),
                ],
                onChanged: onProvinceChanged,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AraUi.activeFill : AraUi.inactiveFillOf(context);
    final fg = selected
        ? AraUi.activeForeground
        : AraUi.inactiveForegroundOf(context);
    final border = selected ? AraUi.activeFill : AraUi.inactiveBorderOf(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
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

class _HubGuideCard extends StatelessWidget {
  const _HubGuideCard({
    required this.guide,
    required this.saved,
    required this.liked,
    required this.onTap,
  });

  final GuideItem guide;
  final bool saved;
  final bool liked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = guide.kategori;
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cat.accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(cat.icon, size: 13, color: cat.accentColor),
                        const SizedBox(width: 4),
                        Text(
                          guide.effectiveBadge,
                          style: TextStyle(
                            color: cat.accentColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (guide.ucretsizMi) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E7E6C).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Ücretsiz',
                        style: TextStyle(
                          color: Color(0xFF1E7E6C),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (saved)
                    const Icon(
                      Icons.bookmark_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                guide.baslik,
                style: TextStyle(
                  color: strong,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (guide.altBaslik.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  guide.altBaslik,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.38),
                ),
              ],
              ViewCountLabel(
                viewId: ViewCounterService.keyFor(
                  ViewCategory.rehber,
                  '',
                  guide.id,
                ),
                minCount: 10,
                topPadding: 6,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (guide.bagliIller.isNotEmpty)
                    Expanded(
                      child: Text(
                        guide.bagliIller.take(3).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (liked) ...[
                    const Icon(
                      Icons.thumb_up_alt_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE65100),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Rehberi Aç',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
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
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasFilter, required this.onReset});

  final bool hasFilter;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AraUi.cardBorderOf(context)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.explore_off_rounded,
            size: 32,
            color: AraUi.mutedTextOf(context),
          ),
          const SizedBox(height: 8),
          Text(
            hasFilter
                ? 'Bu filtrede rehber bulunamadı'
                : 'Şu an aktif rehber bulunmuyor',
            style: TextStyle(
              color: AppColors.textStrongOf(context),
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          if (hasFilter) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onReset,
              child: const Text('Filtreleri Temizle'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CommunitySuggestCard extends StatelessWidget {
  const _CommunitySuggestCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final softBg = AppColors.primarySoftOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: softBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.tips_and_updates_rounded,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Senin şehrinde ücretsiz hizmet var mı?',
                  style: TextStyle(
                    color: strong,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Ücretsiz belediye plajı, kent lokantası, ring hattı veya rota ipucu öner; incelenip yayınlansın.',
            style: TextStyle(color: muted, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'Ücretsiz Hizmet Öner',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
