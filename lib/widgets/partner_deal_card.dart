import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';
import '../services/view_counter_service.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/maps_launch.dart';
import 'partner_network_image.dart';
import 'view_count_label.dart';

/// Standart iş birliği kartı: sol önizleme görseli + işletme/indirim özeti +
/// hızlı WhatsApp / Ara / Yol Tarifi butonları. Kartın ya da görselin her yerine
/// dokununca detay sayfası açılır.
class PartnerDealCard extends StatelessWidget {
  const PartnerDealCard({
    super.key,
    required this.deal,
    required this.onOpen,
  });

  final PartnerDeal deal;
  final VoidCallback onOpen;

  Future<void> _launchExternal(BuildContext context, Uri? uri) async {
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cat = deal.kategori;
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final viewId = ViewCounterService.keyFor(
      ViewCategory.isbirligi,
      deal.il,
      deal.id,
    );

    final highlighted = deal.yildizliMi || deal.listeSabitMi;
    final isDark = AppColors.isDark(context);
    final cardFill = deal.yildizliMi
        ? Color.alphaBlend(
            const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.13 : 0.08),
            surface,
          )
        : surface;
    final cardBorderColor = deal.yildizliMi
        ? const Color(0xFFF59E0B)
        : deal.listeSabitMi
        ? AppColors.primary
        : border;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: deal.yildizliMi
            ? [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: cardFill,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: cardBorderColor,
                width: highlighted ? 1.6 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (deal.yildizliMi || deal.listeSabitMi) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (deal.yildizliMi)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  deal.effectiveStarBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (deal.listeSabitMi)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.push_pin_rounded,
                                size: 11.5,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'ÖNE SABİTLİ',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 84,
                      height: 84,
                      child: PartnerNetworkImage(
                        imageUrl: deal.primaryImageUrl,
                        category: cat,
                        iconSize: 30,
                        memCacheWidth: 280,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: cat.accentColor.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                cat.shortLabel.toUpperCase(),
                                style: TextStyle(
                                  color: cat.accentColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              deal.locationLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          deal.indirimBaslik,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFEA580C),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          deal.isletmeAdi,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: strong,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (deal.aciklama.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            deal.aciklama,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: muted,
                              fontSize: 12,
                              height: 1.32,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              ViewCountLabel(viewId: viewId, topPadding: 6, minCount: 1),
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (deal.whatsappUri != null)
                    _CardMiniAction(
                      icon: Icons.chat_rounded,
                      label: 'WhatsApp',
                      bg: const Color(0xFF16A34A),
                      fg: Colors.white,
                      onTap: () {
                        unawaited(
                          PartnerDealRepository.instance.recordConversionEvent(
                            deal.id,
                            PartnerConversionEvent.whatsapp,
                          ),
                        );
                        _launchExternal(context, deal.whatsappUri);
                      },
                    ),
                  if (deal.phoneTelUri != null)
                    _CardMiniAction(
                      icon: Icons.phone_rounded,
                      label: 'Ara',
                      bg: AraUi.secondaryActionFillOf(context),
                      fg: strong,
                      borderColor: AraUi.secondaryActionBorderOf(context),
                      onTap: () {
                        unawaited(
                          PartnerDealRepository.instance.recordConversionEvent(
                            deal.id,
                            PartnerConversionEvent.phone,
                          ),
                        );
                        _launchExternal(context, deal.phoneTelUri);
                      },
                    ),
                  _CardMiniAction(
                    icon: Icons.directions_rounded,
                    label: 'Yol Tarifi',
                    bg: AraUi.secondaryActionFillOf(context),
                    fg: strong,
                    borderColor: AraUi.secondaryActionBorderOf(context),
                    onTap: () {
                      unawaited(
                        PartnerDealRepository.instance.recordConversionEvent(
                          deal.id,
                          PartnerConversionEvent.map,
                        ),
                      );
                      openInNativeMaps(
                        context,
                        query: '${deal.isletmeAdi}, ${deal.locationLabel}',
                        latitude: deal.enlem,
                        longitude: deal.boylam,
                      );
                    },
                  ),
                  if (deal.indirimKodu.isNotEmpty)
                    _CardMiniAction(
                      icon: Icons.confirmation_number_outlined,
                      label: 'Kod: ${deal.indirimKodu}',
                      bg: cat.accentColor.withValues(alpha: 0.1),
                      fg: cat.accentColor,
                      onTap: onOpen,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class _CardMiniAction extends StatelessWidget {
  const _CardMiniAction({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
    this.borderColor,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color? borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: borderColor == null ? null : Border.all(color: borderColor!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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

/// Fiyatsız, temiz "İşletmeniz Burada Yer Alsın! → Hemen Başvur" çağrı bandı.
class PartnerBecomePartnerBanner extends StatelessWidget {
  const PartnerBecomePartnerBanner({super.key, required this.onApplyTap});

  final VoidCallback onApplyTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF0E7490)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.handshake_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'İşletmeniz Burada Yer Alsın!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Gezginlere özel fırsat sunun, Rotalink vitrininde yer alın.',
                      style: TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontSize: 11.5,
                        height: 1.32,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: onApplyTap,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6D00),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Hemen Başvur',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filtrelenmiş iş birliklerini haritada / yol tarifinde seçtiren alt panel.
Future<void> showPartnerDealsMapSheet(
  BuildContext context, {
  required List<PartnerDeal> deals,
  required ValueChanged<PartnerDeal> onOpenDeal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final strong = AppColors.textStrongOf(ctx);
      final muted = AraUi.mutedTextOf(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Haritada Gör (${deals.length} İşletme)',
                style: TextStyle(
                  color: strong,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Konumunu haritada açmak istediğiniz anlaşmalı işletmeyi seçin.',
                style: TextStyle(color: muted, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: deals.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final d = deals[idx];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: AraUi.cardBorderOf(ctx)),
                      ),
                      leading: CircleAvatar(
                        backgroundColor:
                            d.kategori.accentColor.withValues(alpha: 0.14),
                        child: Icon(
                          d.kategori.icon,
                          color: d.kategori.accentColor,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        d.isletmeAdi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: strong,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${d.indirimBaslik} · ${d.locationLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      trailing: IconButton(
                        tooltip: 'Haritada aç',
                        icon: const Icon(
                          Icons.directions_rounded,
                          color: AppColors.primary,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          openInNativeMaps(
                            context,
                            query: '${d.isletmeAdi}, ${d.locationLabel}',
                            latitude: d.enlem,
                            longitude: d.boylam,
                          );
                        },
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        onOpenDeal(d);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
