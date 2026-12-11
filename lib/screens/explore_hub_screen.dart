import 'package:flutter/material.dart';

import '../data/campaign_repository.dart';
import '../data/guide_repository.dart';
import '../models/campaign.dart';
import '../models/guide_item.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';

/// Alt menüdeki "Keşfet" sekmesi — iki büyük kartla Kampanyalar ve
/// Rehberler & Ücretsiz İmkânlar merkezine ayırır; altta son eklenen rehberleri gösterir.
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

class _ExploreHubScreenState extends State<ExploreHubScreen> {
  late final Stream<List<Campaign>> _campaignsStream;

  @override
  void initState() {
    super.initState();
    _campaignsStream = CampaignRepository.instance.watchCampaignsOrdered();
    GuideRepository.instance.ensureLocalDataReady();
  }

  @override
  Widget build(BuildContext context) {
    final pageBg = AraUi.pageOf(context);
    final surface = AppColors.surfaceOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              decoration: BoxDecoration(
                color: surface,
                border: Border(
                  bottom: BorderSide(color: AraUi.cardBorderOf(context)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Keşfet',
                          style: TextStyle(
                            color: strong,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoftOf(context),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Fırsatlar & Rehberler',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Kampanyaları ve ücretsiz kamu/belediye imkânlarını keşfet',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<Campaign>>(
                stream: _campaignsStream,
                initialData: CampaignRepository.instance.currentCampaigns,
                builder: (context, campaignSnap) {
                  final campaignCount = campaignSnap.data?.length ?? 0;
                  return ListenableBuilder(
                    listenable: GuideRepository.instance.revision,
                    builder: (context, _) {
                      final guides = GuideRepository.instance.activeGuides();
                      final recentGuides = guides.take(3).toList(
                        growable: false,
                      );

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        children: [
                          _BigExploreCard(
                            gradientColors: const [
                              Color(0xFFD84315),
                              Color(0xFFF57C00),
                            ],
                            icon: Icons.card_giftcard_rounded,
                            badges: [
                              _HeroPill(
                                text: campaignCount > 0
                                    ? '$campaignCount Aktif'
                                    : 'Aktif Fırsatlar',
                                bg: Colors.white,
                                fg: const Color(0xFFD84315),
                              ),
                            ],
                            title: 'Kampanyalar',
                            subtitle:
                                'Seyahat, ulaşım, kamu çalışanı indirimleri ve Rotalink duyuruları.',
                            footerLeft: 'Ara · Filtrele · Bildirim Al',
                            footerAction: 'İncele →',
                            onTap: widget.onOpenCampaigns,
                          ),
                          const SizedBox(height: 14),
                          _BigExploreCard(
                            gradientColors: const [
                              Color(0xFF007B8F),
                              Color(0xFF1E7E6C),
                            ],
                            icon: Icons.explore_rounded,
                            badges: [
                              const _HeroPill(
                                text: 'YENİ',
                                bg: Color(0xFFFCD34D),
                                fg: Color(0xFF15262D),
                              ),
                              if (guides.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                _HeroPill(
                                  text: '${guides.length} Rehber',
                                  bg: Colors.white,
                                  fg: const Color(0xFF007B8F),
                                ),
                              ],
                            ],
                            title: 'Rehberler & Ücretsiz İmkânlar',
                            subtitle:
                                'Doğu Ekspresi, ücretsiz belediye plajları, kent lokantaları ve kamu kampları.',
                            footerLeft: 'İl Filtresi · Misafirhane Köprüsü',
                            footerAction: 'Keşfet →',
                            onTap: widget.onOpenGuides,
                          ),
                          if (recentGuides.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'SON EKLENENLER',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Güncel sıralama',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            for (final guide in recentGuides) ...[
                              _RecentGuideTile(
                                guide: guide,
                                onTap: () => widget.onOpenGuide(guide),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ],
                      );
                    },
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

class _BigExploreCard extends StatelessWidget {
  const _BigExploreCard({
    required this.gradientColors,
    required this.icon,
    required this.badges,
    required this.title,
    required this.subtitle,
    required this.footerLeft,
    required this.footerAction,
    required this.onTap,
  });

  final List<Color> gradientColors;
  final IconData icon;
  final List<Widget> badges;
  final String title;
  final String subtitle;
  final String footerLeft;
  final String footerAction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: gradientColors.first,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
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
