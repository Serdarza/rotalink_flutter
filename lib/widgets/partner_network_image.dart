import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/partner_deal_repository.dart';
import '../models/partner_deal.dart';

/// İş birliği fotoğraflarını 30 günlük disk önbelleğiyle gösterir; URL boşsa veya
/// ağ/önbellek hatası olursa kategori rengi ve ikonuyla yumuşak yedek çizer.
class PartnerNetworkImage extends StatelessWidget {
  const PartnerNetworkImage({
    super.key,
    required this.imageUrl,
    required this.category,
    this.fit = BoxFit.cover,
    this.iconSize = 34,
    this.memCacheWidth,
    this.memCacheHeight,
  });

  final String? imageUrl;
  final PartnerCategory category;
  final BoxFit fit;
  final double iconSize;
  final int? memCacheWidth;
  final int? memCacheHeight;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    if (url == null || url.isEmpty) {
      return _CategoryFallback(category: category, iconSize: iconSize);
    }

    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: kIsWeb ? null : PartnerImageCacheManager.instance,
      fit: fit,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, _) =>
          _CategoryFallback(category: category, iconSize: iconSize * 0.85),
      errorWidget: (_, _, _) =>
          _CategoryFallback(category: category, iconSize: iconSize),
    );
  }
}

class _CategoryFallback extends StatelessWidget {
  const _CategoryFallback({required this.category, required this.iconSize});

  final PartnerCategory category;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final base = category.accentColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            base.withValues(alpha: 0.88),
            Color.lerp(base, const Color(0xFF0F172A), 0.42) ?? base,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          category.icon,
          color: Colors.white.withValues(alpha: 0.9),
          size: iconSize,
        ),
      ),
    );
  }
}
