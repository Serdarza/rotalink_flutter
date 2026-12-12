import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/firebase_rota_repository.dart';
import '../data/guide_engagement_store.dart';
import '../models/guide_item.dart';
import '../services/view_counter_service.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/action_link_parser.dart';
import '../utils/main_map_search.dart';
import '../utils/search_normalize.dart';
import '../widgets/view_count_label.dart';

/// Tekil rehber detay ekranı — 1 dakikalık özet, pratik maddeler,
/// ilgili il misafirhane köprüsü ve kaydet/faydalı/paylaş eylemleri.
class GuideDetailScreen extends StatelessWidget {
  const GuideDetailScreen({
    super.key,
    required this.guide,
    required this.repository,
    required this.onOpenProvince,
  });

  final GuideItem guide;
  final FirebaseRotaRepository repository;
  final ValueChanged<String> onOpenProvince;

  int _facilityCountForProvince(String il) {
    final data = repository.currentState;
    if (data == null) return 0;
    final list = MainMapSearch.tesisKaynagiArama(
      aramaIcinTumTesisler: data.aramaIcinTumTesisler,
      misafirhaneler: data.misafirhaneler,
    );
    final target = normalizeForSearch(il);
    return list.where((m) => normalizeForSearch(m.il) == target).length;
  }

  Future<void> _openOfficialLink(
    BuildContext context,
    ParsedActionLink link,
  ) async {
    final ok = await launchUrl(link.uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            link.kind == ActionLinkKind.phone
                ? 'Arama ekranı açılamadı'
                : 'Resmi bağlantı açılamadı',
          ),
        ),
      );
    }
  }

  Future<void> _shareGuide() async {
    final buf = StringBuffer()..writeln(guide.baslik);
    if (guide.altBaslik.isNotEmpty) buf.writeln(guide.altBaslik);
    if (guide.resmiLink.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('Resmi bilgi: ${guide.resmiLink}');
    }
    buf
      ..writeln()
      ..writeln('Rotalink Rehberler & Ücretsiz İmkânlar');
    await Share.share(buf.toString().trim(), subject: guide.baslik);
  }

  @override
  Widget build(BuildContext context) {
    final cat = guide.kategori;
    final pageBg = AraUi.pageOf(context);
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final listenable = Listenable.merge([
      GuideEngagementStore.instance.savedIds,
      GuideEngagementStore.instance.likedIds,
    ]);
    final viewId = ViewCounterService.keyFor(
      ViewCategory.rehber,
      '',
      guide.id,
    );
    final actionLink = ActionLinkParser.parse(guide.resmiLink);

    return ViewRecorder(
      viewId: viewId,
      child: Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(
          title: Text(guide.effectiveBadge),
          backgroundColor: cat.accentColor,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: ListenableBuilder(
          listenable: listenable,
          builder: (context, _) {
            final saved = GuideEngagementStore.instance.isSaved(guide.id);
            final liked = GuideEngagementStore.instance.isLiked(guide.id);

            return ListView(
              padding: const EdgeInsets.only(bottom: 28),
              children: [
                _HeroBanner(guide: guide),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ViewCountLabel(
                    viewId: viewId,
                    minCount: 10,
                    topPadding: 10,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (guide.ozetKutular.isNotEmpty) ...[
                      _QuickFactsCard(
                        facts: guide.ozetKutular,
                        surface: surface,
                        border: border,
                        strong: strong,
                        muted: muted,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (guide.maddeler.isNotEmpty) ...[
                      _PracticalBulletsCard(
                        bullets: guide.maddeler,
                        accent: cat.accentColor,
                        surface: surface,
                        border: border,
                        strong: strong,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (actionLink != null) ...[
                      _OfficialActionButton(
                        link: actionLink,
                        onPressed: () =>
                            unawaited(_openOfficialLink(context, actionLink)),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (guide.bagliIller.isNotEmpty) ...[
                      _ProvinceBridgeCard(
                        provinces: guide.bagliIller,
                        countFor: _facilityCountForProvince,
                        onOpenProvince: onOpenProvince,
                      ),
                      const SizedBox(height: 12),
                    ],
                    _ActionBar(
                      saved: saved,
                      liked: liked,
                      onToggleLike: () => unawaited(
                        GuideEngagementStore.instance.toggleLiked(guide.id),
                      ),
                      onToggleSave: () => unawaited(
                        GuideEngagementStore.instance.toggleSaved(guide.id),
                      ),
                      onShare: () => unawaited(_shareGuide()),
                    ),
                  ],
                ),
              ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.guide});

  final GuideItem guide;

  @override
  Widget build(BuildContext context) {
    final cat = guide.kategori;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cat.accentColor, cat.gradientEnd],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(cat.icon, size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      guide.effectiveBadge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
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
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Ücretsiz',
                    style: TextStyle(
                      color: cat.accentColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (guide.guncellemeTarihi.isNotEmpty)
                Text(
                  guide.guncellemeTarihi,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            guide.baslik,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          if (guide.altBaslik.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              guide.altBaslik,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickFactsCard extends StatelessWidget {
  const _QuickFactsCard({
    required this.facts,
    required this.surface,
    required this.border,
    required this.strong,
    required this.muted,
  });

  final List<GuideFact> facts;
  final Color surface;
  final Color border;
  final Color strong;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1 Dakikada Özet',
            style: TextStyle(
              color: strong,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final fact in facts)
                    SizedBox(
                      width: tileWidth,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AraUi.trackFillOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fact.etiket,
                              style: TextStyle(color: muted, fontSize: 11.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              fact.deger,
                              style: TextStyle(
                                color: strong,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PracticalBulletsCard extends StatelessWidget {
  const _PracticalBulletsCard({
    required this.bullets,
    required this.accent,
    required this.surface,
    required this.border,
    required this.strong,
  });

  final List<String> bullets;
  final Color accent;
  final Color surface;
  final Color border;
  final Color strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pratik Bilgiler & Dikkat Edilecekler',
            style: TextStyle(
              color: strong,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in bullets) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      color: strong,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
            if (item != bullets.last) const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }
}

class _ProvinceBridgeCard extends StatelessWidget {
  const _ProvinceBridgeCard({
    required this.provinces,
    required this.countFor,
    required this.onOpenProvince,
  });

  final List<String> provinces;
  final int Function(String il) countFor;
  final ValueChanged<String> onOpenProvince;

  @override
  Widget build(BuildContext context) {
    final softBg = AppColors.primarySoftOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final chipBg = AppColors.surfaceOf(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: softBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bed_rounded, color: AppColors.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'İlgili İllerdeki Kamu Misafirhaneleri',
                  style: TextStyle(
                    color: strong,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Tek dokunuşla ilgili şehirdeki misafirhaneleri ve fiyatları görüntüleyin:',
            style: TextStyle(color: muted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final il in provinces)
                Builder(
                  builder: (context) {
                    final n = countFor(il);
                    final label = n > 0 ? '$il ($n tesis) →' : '$il →';
                    return ActionChip(
                      backgroundColor: chipBg,
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.4),
                      ),
                      label: Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: () => onOpenProvince(il),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.saved,
    required this.liked,
    required this.onToggleLike,
    required this.onToggleSave,
    required this.onShare,
  });

  final bool saved;
  final bool liked;
  final VoidCallback onToggleLike;
  final VoidCallback onToggleSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final inactiveFg = AraUi.inactiveForegroundOf(context);
    final inactiveBg = AraUi.secondaryActionFillOf(context);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ActionButton(
              icon: liked
                  ? Icons.thumb_up_alt_rounded
                  : Icons.thumb_up_off_alt_rounded,
              label: liked ? 'Faydalı ✓' : 'Faydalı',
              bg: liked ? AppColors.primary : inactiveBg,
              fg: liked ? Colors.white : inactiveFg,
              onTap: onToggleLike,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              icon: saved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              label: saved ? 'Kayıtlı' : 'Kaydet',
              bg: saved ? AppColors.primarySoftOf(context) : inactiveBg,
              fg: saved ? AppColors.primary : inactiveFg,
              onTap: onToggleSave,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ActionButton(
              icon: Icons.share_rounded,
              label: 'Paylaş',
              bg: const Color(0xFF1E7E6C),
              fg: Colors.white,
              onTap: onShare,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfficialActionButton extends StatelessWidget {
  const _OfficialActionButton({
    required this.link,
    required this.onPressed,
  });

  final ParsedActionLink link;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (bg, icon, label) = switch (link.kind) {
      ActionLinkKind.phone => (
        const Color(0xFF1E8E3E),
        Icons.call_rounded,
        'Hemen Ara (${link.displayLabel})',
      ),
      ActionLinkKind.email => (
        const Color(0xFFE65100),
        Icons.mail_outline_rounded,
        'E-posta Gönder (${link.displayLabel})',
      ),
      ActionLinkKind.web => (
        const Color(0xFFE65100),
        Icons.open_in_new_rounded,
        'Resmi Kaynağı Aç',
      ),
    };

    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        elevation: 2,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      icon: Icon(icon, size: 19),
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
