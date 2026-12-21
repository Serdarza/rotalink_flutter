import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';
import '../services/view_counter_service.dart';
import '../theme/app_colors.dart';
import '../theme/ara_ui.dart';
import '../utils/maps_launch.dart';
import 'partner_deal_detail_helpers.dart';
import '../widgets/partner_network_image.dart';
import '../widgets/view_count_label.dart';

/// İş birliği detay sayfası: kaydırılabilir fotoğraf galerisi, kopyalanabilir
/// indirim kodu, kullanım şartları, WhatsApp / Arama / Yol Tarifi / Web.
class PartnerDealDetailScreen extends StatefulWidget {
  const PartnerDealDetailScreen({super.key, required this.deal});

  final PartnerDeal deal;

  @override
  State<PartnerDealDetailScreen> createState() =>
      _PartnerDealDetailScreenState();
}

class _PartnerDealDetailScreenState extends State<PartnerDealDetailScreen> {
  final PageController _galleryCtrl = PageController();
  int _photoIndex = 0;

  @override
  void initState() {
    super.initState();
    unawaited(
      PartnerDealRepository.instance.recordConversionEvent(
        widget.deal.id,
        PartnerConversionEvent.view,
      ),
    );
  }

  @override
  void dispose() {
    _galleryCtrl.dispose();
    super.dispose();
  }

  Future<void> _launchExternal(Uri? uri, String failMsg) async {
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failMsg)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failMsg)),
        );
      }
    }
  }

  Future<void> _copyCode() async {
    final code = widget.deal.indirimKodu;
    if (code.isEmpty) return;
    unawaited(
      PartnerDealRepository.instance.recordConversionEvent(
        widget.deal.id,
        PartnerConversionEvent.codeCopy,
      ),
    );
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('İndirim kodu kopyalandı: $code'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _shareDeal() async {
    final d = widget.deal;
    final buf = StringBuffer()
      ..writeln('${d.isletmeAdi} (${d.locationLabel})')
      ..writeln('Fırsat: ${d.indirimBaslik}');
    if (d.indirimKodu.isNotEmpty) {
      buf.writeln('Rotalink Kodu: ${d.indirimKodu}');
    }
    if (d.aciklama.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(d.aciklama);
    }
    buf
      ..writeln()
      ..writeln('Rotalink Keşfet · İş Birlikleri');
    await Share.share(buf.toString().trim(), subject: d.isletmeAdi);
  }

  @override
  Widget build(BuildContext context) {
    final deal = widget.deal;
    final cat = deal.kategori;
    final pageBg = AraUi.pageOf(context);
    final surface = AppColors.surfaceOf(context);
    final border = AraUi.cardBorderOf(context);
    final strong = AppColors.textStrongOf(context);
    final muted = AraUi.mutedTextOf(context);
    final viewId = ViewCounterService.keyFor(
      ViewCategory.isbirligi,
      deal.il,
      deal.id,
    );
    final photos = deal.gorseller;
    final photoCount = photos.isEmpty ? 1 : photos.length;

    return ViewRecorder(
      viewId: viewId,
      child: Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(
          title: Text(cat.label),
          backgroundColor: cat.accentColor,
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            IconButton(
              tooltip: 'Paylaş',
              onPressed: _shareDeal,
              icon: const Icon(Icons.share_rounded),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            // Kapak / kaydırılabilir fotoğraf galerisi
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 228,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _galleryCtrl,
                      itemCount: photoCount,
                      onPageChanged: (i) => setState(() => _photoIndex = i),
                      itemBuilder: (_, idx) => PartnerNetworkImage(
                        imageUrl: photos.isEmpty ? null : photos[idx],
                        category: cat,
                        iconSize: 48,
                        memCacheWidth: 1200,
                      ),
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.16),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.68),
                            ],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: 12,
                      right: 12,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (deal.vitrinMi)
                            const PartnerHeroTag(
                              text: 'VİTRİN FIRSATI',
                              bg: Color(0xFFF59E0B),
                              fg: Color(0xFF1F2937),
                            ),
                          if (deal.yildizliMi && deal.effectiveStarBadge.isNotEmpty)
                            PartnerHeroTag(
                              text: '★ ${deal.effectiveStarBadge}',
                              bg: const Color(0xFFD97706),
                              fg: Colors.white,
                            ),
                          PartnerHeroTag(
                            text: 'Doğrulanmış Ortak',
                            bg: Colors.black.withValues(alpha: 0.56),
                            fg: Colors.white,
                          ),
                          if (deal.sonGunLabel != null)
                            PartnerHeroTag(
                              text: 'Son Gün: ${deal.sonGunLabel}',
                              bg: Colors.black.withValues(alpha: 0.56),
                              fg: Colors.white,
                            ),
                        ],
                      ),
                    ),
                    if (photoCount > 1)
                      Positioned(
                        right: 12,
                        bottom: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            '${_photoIndex + 1} / $photoCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 14,
                      right: photoCount > 1 ? 74 : 14,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF6D00),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              deal.indirimBaslik,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            deal.isletmeAdi,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (photoCount > 1) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 54,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final selected = idx == _photoIndex;
                    return GestureDetector(
                      onTap: () => _galleryCtrl.animateToPage(
                        idx,
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOut,
                      ),
                      child: Container(
                        width: 74,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? cat.accentColor : border,
                            width: selected ? 2.2 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: PartnerNetworkImage(
                          imageUrl: photos[idx],
                          category: cat,
                          iconSize: 20,
                          memCacheWidth: 240,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Konum + görüntülenme bilgisi
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 18,
                        color: cat.accentColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          deal.locationLabel,
                          style: TextStyle(
                            color: strong,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cat.accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          cat.shortLabel,
                          style: TextStyle(
                            color: cat.accentColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ViewCountLabel(viewId: viewId, topPadding: 6, minCount: 1),
                  if (deal.aciklama.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      deal.aciklama,
                      style: TextStyle(
                        color: muted,
                        fontSize: 14,
                        height: 1.48,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Tek dokunuşla kopyalanabilir indirim kodu
            if (deal.indirimKodu.isNotEmpty) ...[
              const SizedBox(height: 12),
              Material(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: _copyCode,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: cat.accentColor.withValues(alpha: 0.45),
                      ),
                      color: cat.accentColor.withValues(alpha: 0.08),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.confirmation_number_rounded,
                          color: cat.accentColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Rotalink İndirim Kodu',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                deal.indirimKodu,
                                style: TextStyle(
                                  color: strong,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: cat.accentColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Kopyala',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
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
              ),
            ],

            // İletişim & Harita Butonları
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (deal.whatsappUri != null)
                  PartnerDetailActionButton(
                    icon: Icons.chat_rounded,
                    label: 'WhatsApp ile Yaz',
                    bg: const Color(0xFF16A34A),
                    fg: Colors.white,
                    onTap: () {
                      unawaited(
                        PartnerDealRepository.instance.recordConversionEvent(
                          deal.id,
                          PartnerConversionEvent.whatsapp,
                        ),
                      );
                      _launchExternal(
                        deal.whatsappUri,
                        'WhatsApp açılamadı',
                      );
                    },
                  ),
                if (deal.phoneTelUri != null)
                  PartnerDetailActionButton(
                    icon: Icons.phone_rounded,
                    label: 'Telefonla Ara',
                    bg: AppColors.primary,
                    fg: Colors.white,
                    onTap: () {
                      unawaited(
                        PartnerDealRepository.instance.recordConversionEvent(
                          deal.id,
                          PartnerConversionEvent.phone,
                        ),
                      );
                      _launchExternal(
                        deal.phoneTelUri,
                        'Arama başlatılamadı',
                      );
                    },
                  ),
                PartnerDetailActionButton(
                  icon: Icons.directions_rounded,
                  label: 'Yol Tarifi Al',
                  bg: surface,
                  fg: strong,
                  borderColor: border,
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
                if (deal.safeWebUri != null)
                  PartnerDetailActionButton(
                    icon: Icons.language_rounded,
                    label: 'Resmî Web Sitesi',
                    bg: surface,
                    fg: strong,
                    borderColor: border,
                    onTap: () {
                      unawaited(
                        PartnerDealRepository.instance.recordConversionEvent(
                          deal.id,
                          PartnerConversionEvent.web,
                        ),
                      );
                      _launchExternal(
                        deal.safeWebUri,
                        'Web sitesi açılamadı',
                      );
                    },
                  ),
              ],
            ),

            // Katılım & Kullanım Şartları
            if (deal.sartlar.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fırsat Koşulları & Notlar',
                      style: TextStyle(
                        color: strong,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final s in deal.sartlar)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: cat.accentColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s,
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 13.5,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
