import 'dart:async';

import 'package:flutter/material.dart';

import '../data/facility_follow_store.dart';
import '../data/favorites_repository.dart';
import '../data/kamp_repository.dart';
import '../models/misafirhane.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../theme/system_ui.dart';
import '../widgets/kamp_rotalari_view.dart';

enum FavoritesHubTab { favorites, followed }

/// Kaydedilen tesisler ve takip edilen tesis/kamp bildirimleri ekranı.
class FavoritesHubScreen extends StatefulWidget {
  const FavoritesHubScreen({
    super.key,
    required this.onBack,
    required this.onOpenMap,
    required this.onExplore,
    this.onOpenFacilityQuery,
    this.initialTab = FavoritesHubTab.favorites,
  });

  final VoidCallback onBack;
  final VoidCallback onOpenMap;
  final VoidCallback onExplore;
  final ValueChanged<String>? onOpenFacilityQuery;
  final FavoritesHubTab initialTab;

  @override
  State<FavoritesHubScreen> createState() => _FavoritesHubScreenState();
}

class _FavoritesHubScreenState extends State<FavoritesHubScreen> {
  final _repository = FavoritesRepository();
  late Future<List<Misafirhane>> _favorites;
  late FavoritesHubTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _favorites = _repository.load();
    unawaited(FacilityFollowStore.instance.ensureLoaded());
  }

  @override
  void didUpdateWidget(covariant FavoritesHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab && _tab != widget.initialTab) {
      setState(() => _tab = widget.initialTab);
    }
  }

  Future<void> _removeFavorite(Misafirhane facility) async {
    final updated = await _repository.toggle(facility);
    if (!mounted) return;
    setState(() => _favorites = Future.value(updated));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${facility.isim} favorilerden çıkarıldı.')),
    );
  }

  Future<void> _unfollow(FollowedItem item) async {
    await FacilityFollowStore.instance.unfollow(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${item.isim} takipten çıkarıldı.')),
    );
  }

  Future<void> _openFollowedItem(FollowedItem item) async {
    await FacilityFollowStore.instance.markRead(item.id);
    if (!mounted) return;
    if (item.kind == FollowedKind.camp) {
      if (KampRepository.instance.items.value.isEmpty) {
        await KampRepository.instance.ensureLoaded();
        if (!mounted) return;
      }
      KampAlani? match;
      for (final c in KampRepository.instance.items.value) {
        if (FacilityFollowStore.campId(c) == item.id) {
          match = c;
          break;
        }
      }
      if (match != null) {
        await showKampDetay(context, match);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kamp kaydı henüz yüklenmedi, haritadan açabilirsiniz.'),
        ),
      );
      return;
    }

    if (widget.onOpenFacilityQuery != null) {
      widget.onOpenFacilityQuery!(item.isim);
    } else {
      widget.onOpenMap();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: RotalinkSystemUi.forBrightness(Theme.of(context).brightness),
      child: Material(
        color: AraUi.pageOf(context),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _Header(onBack: widget.onBack, tab: _tab),
              ValueListenableBuilder<Map<String, FollowedItem>>(
                valueListenable: FacilityFollowStore.instance.items,
                builder: (context, followedMap, _) {
                  final followedCount = followedMap.length;
                  final unreadCount = followedMap.values
                      .where((e) => e.hasUnreadUpdate)
                      .length;
                  return _HubTabBar(
                    tab: _tab,
                    followedCount: followedCount,
                    unreadCount: unreadCount,
                    onSelect: (next) => setState(() => _tab = next),
                  );
                },
              ),
              Expanded(
                child: _tab == FavoritesHubTab.favorites
                    ? _buildFavoritesBody(context)
                    : _buildFollowedBody(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFavoritesBody(BuildContext context) {
    return FutureBuilder<List<Misafirhane>>(
      future: _favorites,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }
        final favorites = snapshot.data ?? const [];
        if (favorites.isEmpty) {
          return _EmptyState(onExplore: widget.onExplore);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text(
              '${favorites.length}/${FavoritesRepository.maxFavorites} '
              'tesis kaydedildi',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final facility in favorites.reversed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _FavoriteCard(
                  facility: facility,
                  onTap: widget.onOpenMap,
                  onRemove: () => _removeFavorite(facility),
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: widget.onOpenMap,
              icon: const Icon(Icons.map_outlined),
              label: const Text('Tümünü haritada göster'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFollowedBody(BuildContext context) {
    return ValueListenableBuilder<Map<String, FollowedItem>>(
      valueListenable: FacilityFollowStore.instance.items,
      builder: (context, map, _) {
        if (map.isEmpty) {
          return _FollowedEmptyState(onExplore: widget.onExplore);
        }
        final list = map.values.toList()
          ..sort((a, b) {
            if (a.hasUnreadUpdate != b.hasUnreadUpdate) {
              return a.hasUnreadUpdate ? -1 : 1;
            }
            return b.followedAtMs.compareTo(a.followedAtMs);
          });
        final unreadCount = list.where((e) => e.hasUnreadUpdate).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${list.length}/${FacilityFollowStore.maxFollowed} '
                    'tesis ve kamp takip ediliyor',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (unreadCount > 0)
                  TextButton.icon(
                    onPressed: () =>
                        unawaited(FacilityFollowStore.instance.markAllRead()),
                    icon: const Icon(Icons.done_all_rounded, size: 17),
                    label: const Text('Okundu işaretle'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
              ],
            ),
            if (unreadCount > 0) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$unreadCount takip ettiğiniz yerde yeni güncelleme var.',
                        style: TextStyle(
                          color: AppColors.textStrongOf(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (final item in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _FollowedCard(
                  item: item,
                  onTap: () => unawaited(_openFollowedItem(item)),
                  onUnfollow: () => unawaited(_unfollow(item)),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack, required this.tab});

  final VoidCallback onBack;
  final FavoritesHubTab tab;

  @override
  Widget build(BuildContext context) {
    final isFollowed = tab == FavoritesHubTab.followed;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        border: Border(bottom: BorderSide(color: AppColors.borderOf(context))),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Ana sayfaya dön',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              isFollowed ? 'Takiptekiler' : 'Favorilerim',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primarySoftOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isFollowed
                  ? Icons.notifications_active_rounded
                  : Icons.favorite_rounded,
              color: AppColors.primary,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }
}

class _HubTabBar extends StatelessWidget {
  const _HubTabBar({
    required this.tab,
    required this.followedCount,
    required this.unreadCount,
    required this.onSelect,
  });

  final FavoritesHubTab tab;
  final int followedCount;
  final int unreadCount;
  final ValueChanged<FavoritesHubTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceOf(context),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: _SegmentPill(
              selected: tab == FavoritesHubTab.favorites,
              icon: Icons.favorite_rounded,
              label: 'Favoriler',
              onTap: () => onSelect(FavoritesHubTab.favorites),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SegmentPill(
              selected: tab == FavoritesHubTab.followed,
              icon: Icons.notifications_active_rounded,
              label: followedCount > 0
                  ? 'Takiptekiler ($followedCount)'
                  : 'Takiptekiler',
              badgeCount: unreadCount,
              onTap: () => onSelect(FavoritesHubTab.followed),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeCount = 0,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? AppColors.primary
        : AppColors.fieldFillOf(context);
    final fg = selected ? Colors.white : AppColors.textStrongOf(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : AppColors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: TextStyle(
                      color: selected ? AppColors.primary : Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({
    required this.facility,
    required this.onTap,
    required this.onRemove,
  });

  final Misafirhane facility;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  IconData get _icon {
    final type = facility.tip.toLowerCase();
    if (type.contains('ordu')) return Icons.shield_outlined;
    if (type.contains('polis')) return Icons.local_police_outlined;
    if (type.contains('öğret') || type.contains('ogret')) {
      return Icons.school_outlined;
    }
    return Icons.bed_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final location = [
      facility.ilce.trim(),
      facility.il.trim(),
    ].where((part) => part.isNotEmpty).join(' · ');
    final type = facility.tip.trim().isEmpty
        ? 'Konaklama'
        : facility.tip.trim();

    return Material(
      color: AppColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.borderOf(context)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(_icon, color: AppColors.primary, size: 27),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      facility.isim.trim().isEmpty
                          ? 'Tesis'
                          : facility.isim.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 9),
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
                        type,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  Icons.favorite_rounded,
                  color: AppColors.primary,
                ),
                tooltip: 'Favoriden çıkar',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FollowedCard extends StatelessWidget {
  const _FollowedCard({
    required this.item,
    required this.onTap,
    required this.onUnfollow,
  });

  final FollowedItem item;
  final VoidCallback onTap;
  final VoidCallback onUnfollow;

  IconData get _icon {
    if (item.kind == FollowedKind.camp) return Icons.terrain_rounded;
    final type = item.tip.toLowerCase();
    if (type.contains('ordu')) return Icons.shield_outlined;
    if (type.contains('polis')) return Icons.local_police_outlined;
    if (type.contains('öğret') || type.contains('ogret')) {
      return Icons.school_outlined;
    }
    return Icons.bed_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final location = [
      item.ilce.trim(),
      item.il.trim(),
    ].where((part) => part.isNotEmpty).join(' · ');
    final kindLabel = item.kind == FollowedKind.camp ? 'Kamp' : 'Tesis';
    final statusText = item.hasUnreadUpdate && item.lastUpdateSummary != null
        ? item.lastUpdateSummary!
        : (item.lastUpdateSummary ??
              (item.kind == FollowedKind.camp
                  ? 'Ücret ve bilgi takipte'
                  : 'Fiyat ve rezervasyon takipte'));

    return Material(
      color: AppColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(
              color: item.hasUnreadUpdate
                  ? AppColors.primary.withValues(alpha: 0.5)
                  : AppColors.borderOf(context),
              width: item.hasUnreadUpdate ? 1.4 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(_icon, color: AppColors.primary, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.isim,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoftOf(context),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            kindLabel,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (item.hasUnreadUpdate)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Yeni güncelleme',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: item.hasUnreadUpdate
                            ? AppColors.primary
                            : AppColors.textMutedOf(context),
                        fontSize: 12,
                        fontWeight: item.hasUnreadUpdate
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onUnfollow,
                icon: const Icon(
                  Icons.notifications_active_rounded,
                  color: AppColors.primary,
                ),
                tooltip: 'Takipten çıkar',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: AppColors.primarySoftOf(context),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                color: AppColors.primary,
                size: 38,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Henüz favoriniz yok',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Beğendiğiniz tesisleri kaydedin; daha sonra burada ve haritada '
              'kolayca bulun.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textMutedOf(context)),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onExplore,
              icon: const Icon(Icons.explore_outlined),
              label: const Text('Tesisleri keşfet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowedEmptyState extends StatelessWidget {
  const _FollowedEmptyState({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: AppColors.primarySoftOf(context),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.primary,
                size: 38,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Henüz takip ettiğiniz yer yok',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Bir tesis veya kamp sayfasındaki Takip Et ziline dokunun; '
              'fiyat, online rezervasyon veya başvuru bilgisi güncellendiğinde '
              'size haber verelim.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textMutedOf(context)),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onExplore,
              icon: const Icon(Icons.explore_outlined),
              label: const Text('Tesisleri keşfet'),
            ),
          ],
        ),
      ),
    );
  }
}
