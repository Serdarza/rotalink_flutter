import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';
import '../services/view_counter_service.dart';
import '../utils/maps_launch.dart';
import 'partner_network_image.dart';
import 'view_count_label.dart';

/// Üst kısımda 5 saniyede bir otomatik geçiş yapan kapak Vitrin Carousel bileşeni.
/// [onApplyTap] verilirse vitrin geçişlerinin içinde kalıcı ve dikkat çekici
/// sarı "Kampanyanız Burada Yer Alsın!" başvuru slaytı da döner.
class PartnerVitrinCarousel extends StatefulWidget {
  const PartnerVitrinCarousel({
    super.key,
    required this.deals,
    required this.onOpenDeal,
    this.onApplyTap,
    this.autoAdvanceDuration = const Duration(seconds: 5),
  });

  final List<PartnerDeal> deals;
  final ValueChanged<PartnerDeal> onOpenDeal;
  final VoidCallback? onApplyTap;
  final Duration autoAdvanceDuration;

  @override
  State<PartnerVitrinCarousel> createState() => _PartnerVitrinCarouselState();
}

class _PartnerVitrinCarouselState extends State<PartnerVitrinCarousel> {
  late final PageController _pageCtrl;
  Timer? _timer;
  int _index = 0;

  int get _slideCount =>
      widget.deals.length + (widget.onApplyTap != null ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant PartnerVitrinCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCount =
        oldWidget.deals.length + (oldWidget.onApplyTap != null ? 1 : 0);
    if (oldCount != _slideCount) {
      if (_index >= _slideCount) {
        _index = 0;
        if (_pageCtrl.hasClients && _slideCount > 0) {
          _pageCtrl.jumpToPage(0);
        }
      }
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (_slideCount <= 1) return;
    _timer = Timer.periodic(widget.autoAdvanceDuration, (_) {
      if (!mounted || !_pageCtrl.hasClients || _slideCount <= 1) {
        return;
      }
      final next = (_index + 1) % _slideCount;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _goTo(int target) {
    if (_slideCount == 0 || !_pageCtrl.hasClients) return;
    final wrapped = (target + _slideCount) % _slideCount;
    _pageCtrl.animateToPage(
      wrapped,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _restartTimer();
  }

  Future<void> _launchExternal(Uri? uri) async {
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final total = _slideCount;
    if (total == 0) return const SizedBox.shrink();
    final scaledBody = MediaQuery.textScalerOf(context).scale(14);
    final cardHeight = (248 + (scaledBody - 14) * 8).clamp(248.0, 360.0);
    final deals = widget.deals;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: cardHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                NotificationListener<ScrollStartNotification>(
                  onNotification: (n) {
                    if (n.dragDetails != null) _restartTimer();
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pageCtrl,
                    itemCount: total,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, idx) {
                      if (idx >= deals.length && widget.onApplyTap != null) {
                        return _VitrinApplySlideCard(
                          onApplyTap: widget.onApplyTap!,
                        );
                      }
                      final d = deals[idx];
                      return _VitrinSlideCard(
                        deal: d,
                        onOpen: () => widget.onOpenDeal(d),
                        onWhatsapp: d.whatsappUri == null
                            ? null
                            : () {
                                unawaited(
                                  PartnerDealRepository.instance
                                      .recordConversionEvent(
                                        d.id,
                                        PartnerConversionEvent.whatsapp,
                                      ),
                                );
                                _launchExternal(d.whatsappUri);
                              },
                        onCall: d.phoneTelUri == null
                            ? null
                            : () {
                                unawaited(
                                  PartnerDealRepository.instance
                                      .recordConversionEvent(
                                        d.id,
                                        PartnerConversionEvent.phone,
                                      ),
                                );
                                _launchExternal(d.phoneTelUri);
                              },
                        onDirections: () {
                          unawaited(
                            PartnerDealRepository.instance
                                .recordConversionEvent(
                                  d.id,
                                  PartnerConversionEvent.map,
                                ),
                          );
                          openInNativeMaps(
                            context,
                            query: '${d.isletmeAdi}, ${d.locationLabel}',
                            latitude: d.enlem,
                            longitude: d.boylam,
                          );
                        },
                      );
                    },
                  ),
                ),

                // Hikâye ilerleme çubukları
                if (total > 1)
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 10,
                    child: Row(
                      children: List.generate(total, (i) {
                        final active = i == _index;
                        return Expanded(
                          child: Container(
                            height: 3,
                            margin: EdgeInsets.only(
                              right: i == total - 1 ? 0 : 4,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.38),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),

                // Önceki / Sonraki ok butonları
                if (total > 1) ...[
                  Positioned(
                    left: 8,
                    top: 98,
                    child: _NavArrowButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Önceki Vitrin',
                      onTap: () => _goTo(_index - 1),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 98,
                    child: _NavArrowButton(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Sonraki Vitrin',
                      onTap: () => _goTo(_index + 1),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (total > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(total, (i) {
              final active = i == _index;
              return GestureDetector(
                onTap: () => _goTo(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: active ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xFF0E7490)
                        : const Color(0xFF94A3B8).withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

/// Vitrin içinde sürekli dönen dikkat çekici sarı "Kampanyanız Burada Yer Alsın!" slaytı.
class _VitrinApplySlideCard extends StatelessWidget {
  const _VitrinApplySlideCard({required this.onApplyTap});

  final VoidCallback onApplyTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onApplyTap,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFFACC15),
              Color(0xFFF59E0B),
              Color(0xFFEA580C),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              right: -24,
              top: -20,
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
            ),
            Positioned(
              right: 22,
              bottom: -28,
              child: Icon(
                Icons.workspace_premium_rounded,
                size: 120,
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: Color(0xFFFACC15),
                        ),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'ROTALİNK VİTRİN',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFFACC15),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Kampanyanız Burada Yer Alsın!',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 18.5,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Otel, termal, kayak, restoran veya markanıza özel fırsatı binlerce gezginle doğrudan buluşturun.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF1E293B),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.32,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: onApplyTap,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.handshake_rounded, size: 16),
                        label: const Text(
                          'Hemen Başvur →',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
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
    );
  }
}

class _VitrinSlideCard extends StatelessWidget {
  const _VitrinSlideCard({
    required this.deal,
    required this.onOpen,
    this.onWhatsapp,
    this.onCall,
    required this.onDirections,
  });

  final PartnerDeal deal;
  final VoidCallback onOpen;
  final VoidCallback? onWhatsapp;
  final VoidCallback? onCall;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final viewId = ViewCounterService.keyFor(
      ViewCategory.isbirligi,
      deal.il,
      deal.id,
    );

    return GestureDetector(
      onTap: onOpen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PartnerNetworkImage(
            imageUrl: deal.primaryImageUrl,
            category: deal.kategori,
            iconSize: 48,
            memCacheWidth: 1100,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.28),
                  Colors.black.withValues(alpha: 0.14),
                  Colors.black.withValues(alpha: 0.84),
                ],
                stops: const [0, 0.36, 1],
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 20,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'VİTRİN FIRSATI',
                    style: TextStyle(
                      color: Color(0xFF1F2937),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.54),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      deal.locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF6D00),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    deal.indirimBaslik,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  deal.isletmeAdi,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (deal.indirimKodu.isNotEmpty || deal.sonGunLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      [
                        if (deal.indirimKodu.isNotEmpty)
                          'Kod: ${deal.indirimKodu}',
                        if (deal.sonGunLabel != null)
                          'Son Gün: ${deal.sonGunLabel}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Theme(
                  data: Theme.of(context).copyWith(
                    textTheme: Theme.of(context).textTheme.apply(
                      bodyColor: Colors.white.withValues(alpha: 0.84),
                    ),
                  ),
                  child: ViewCountLabel(
                    viewId: viewId,
                    topPadding: 2,
                    minCount: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (onWhatsapp != null)
                      _VitrinQuickButton(
                        icon: Icons.chat_rounded,
                        label: 'WhatsApp',
                        bg: const Color(0xFF16A34A),
                        onTap: onWhatsapp!,
                      ),
                    if (onCall != null)
                      _VitrinQuickButton(
                        icon: Icons.phone_rounded,
                        label: 'Ara',
                        bg: const Color(0xFF0E7490),
                        onTap: onCall!,
                      ),
                    _VitrinQuickButton(
                      icon: Icons.directions_rounded,
                      label: 'Yol Tarifi',
                      bg: Colors.white.withValues(alpha: 0.22),
                      onTap: onDirections,
                    ),
                    _VitrinQuickButton(
                      icon: Icons.arrow_forward_rounded,
                      label: 'Detay',
                      bg: Colors.white.withValues(alpha: 0.22),
                      onTap: onOpen,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VitrinQuickButton extends StatelessWidget {
  const _VitrinQuickButton({
    required this.icon,
    required this.label,
    required this.bg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavArrowButton extends StatelessWidget {
  const _NavArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.42),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}
