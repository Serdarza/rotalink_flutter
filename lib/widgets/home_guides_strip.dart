import 'package:flutter/material.dart';

import '../data/guide_engagement_store.dart';
import '../data/guide_repository.dart';
import '../models/guide_item.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';

/// Ana sayfadaki yatay "Rehberler & Ücretsiz İmkânlar" kart şeridi.
///
/// Aktif ve yayın tarihi aralığında rehber yoksa kendini gizler (`SizedBox.shrink`).
class HomeGuidesStrip extends StatelessWidget {
  const HomeGuidesStrip({
    super.key,
    required this.onOpenAll,
    required this.onOpenGuide,
  });

  final VoidCallback onOpenAll;
  final ValueChanged<GuideItem> onOpenGuide;

  @override
  Widget build(BuildContext context) {
    final listenable = Listenable.merge([
      GuideRepository.instance.revision,
      GuideEngagementStore.instance.savedIds,
    ]);
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final guides = GuideRepository.instance.activeGuides();
        if (guides.isEmpty) return const SizedBox.shrink();

        final textExtra =
            (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(0.0, 28.0);
        final cardHeight = 186.0 + textExtra * 2.4;

        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Rehberler & Ücretsiz İmkânlar',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: onOpenAll,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Tümünü gör →',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: cardHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: guides.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final guide = guides[index];
                    return _HomeGuideCard(
                      guide: guide,
                      saved: GuideEngagementStore.instance.isSaved(guide.id),
                      onTap: () => onOpenGuide(guide),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HomeGuideCard extends StatelessWidget {
  const _HomeGuideCard({
    required this.guide,
    required this.saved,
    required this.onTap,
  });

  final GuideItem guide;
  final bool saved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final muted = AraUi.mutedTextOf(context);
    final cat = guide.kategori;
    final footerText = guide.bagliIller.isNotEmpty
        ? guide.bagliIller.take(2).join(' · ')
        : guide.guncellemeTarihi;

    return SizedBox(
      width: 236,
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [cat.accentColor, cat.gradientEnd],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(cat.icon, size: 13, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      guide.effectiveBadge,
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
                            ),
                          ),
                          if (guide.ucretsizMi) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Ücretsiz',
                                style: TextStyle(
                                  color: cat.accentColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ] else if (saved) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.bookmark_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        guide.baslik,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            guide.altBaslik,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: muted,
                              fontSize: 12,
                              height: 1.32,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                footerText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE65100),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Text(
                                'Aç →',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
