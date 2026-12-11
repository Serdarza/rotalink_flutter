import 'package:flutter/material.dart';

/// Rehberler & Ücretsiz İmkânlar kategori türleri.
enum GuideCategory {
  rota,
  belediye,
  kamu,
  ipucu;

  String get label => switch (this) {
    GuideCategory.rota => 'Özel Rotalar',
    GuideCategory.belediye => 'Ücretsiz Belediye',
    GuideCategory.kamu => 'Kamu İmkânları',
    GuideCategory.ipucu => 'Şehir İpuçları',
  };

  String get shortLabel => switch (this) {
    GuideCategory.rota => 'Özel Rota',
    GuideCategory.belediye => 'Belediye',
    GuideCategory.kamu => 'Kamu İmkânı',
    GuideCategory.ipucu => 'İpucu',
  };

  IconData get icon => switch (this) {
    GuideCategory.rota => Icons.train_rounded,
    GuideCategory.belediye => Icons.account_balance_rounded,
    GuideCategory.kamu => Icons.campaign_rounded,
    GuideCategory.ipucu => Icons.lightbulb_outline_rounded,
  };

  Color get accentColor => switch (this) {
    GuideCategory.rota => const Color(0xFF0F4C5C),
    GuideCategory.belediye => const Color(0xFF1E7E6C),
    GuideCategory.kamu => const Color(0xFF4338CA),
    GuideCategory.ipucu => const Color(0xFFB45309),
  };

  Color get gradientEnd => switch (this) {
    GuideCategory.rota => const Color(0xFF1D7874),
    GuideCategory.belediye => const Color(0xFF2E9E7B),
    GuideCategory.kamu => const Color(0xFF6366F1),
    GuideCategory.ipucu => const Color(0xFFD97706),
  };

  static GuideCategory fromRaw(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'rota':
        return GuideCategory.rota;
      case 'belediye':
        return GuideCategory.belediye;
      case 'kamu':
        return GuideCategory.kamu;
      case 'ipucu':
        return GuideCategory.ipucu;
      default:
        return GuideCategory.ipucu;
    }
  }
}

/// Detay sayfasındaki 1 dakikalık hızlı özet kutusu.
class GuideFact {
  const GuideFact({required this.etiket, required this.deger});

  final String etiket;
  final String deger;
}

/// `rehberler.json` içinde tanımlanan bağımsız rehber / ücretsiz imkân kaydı.
class GuideItem {
  const GuideItem({
    required this.id,
    required this.kategori,
    required this.baslik,
    this.altBaslik = '',
    this.rozet = '',
    this.ucretsizMi = false,
    this.ozetKutular = const [],
    this.maddeler = const [],
    this.resmiLink = '',
    this.bagliIller = const [],
    this.guncellemeTarihi = '',
    this.aktif = true,
    this.yayinBaslangic,
    this.yayinBitis,
    this.oncelik = 100,
  });

  final String id;
  final GuideCategory kategori;
  final String baslik;
  final String altBaslik;
  final String rozet;
  final bool ucretsizMi;
  final List<GuideFact> ozetKutular;
  final List<String> maddeler;
  final String resmiLink;
  final List<String> bagliIller;
  final String guncellemeTarihi;
  final bool aktif;
  final DateTime? yayinBaslangic;
  final DateTime? yayinBitis;
  final int oncelik;

  String get effectiveBadge =>
      rozet.trim().isNotEmpty ? rozet.trim() : kategori.shortLabel;

  /// Belirtilen tarihte (`now` gün bazlı) yayında olup olmadığını döndürür.
  bool isVisibleAt(DateTime now) {
    if (!aktif) return false;
    final today = DateTime(now.year, now.month, now.day);
    if (yayinBaslangic != null) {
      final start = DateTime(
        yayinBaslangic!.year,
        yayinBaslangic!.month,
        yayinBaslangic!.day,
      );
      if (today.isBefore(start)) return false;
    }
    if (yayinBitis != null) {
      final end = DateTime(
        yayinBitis!.year,
        yayinBitis!.month,
        yayinBitis!.day,
      );
      if (today.isAfter(end)) return false;
    }
    return true;
  }

  static List<GuideItem> parseListFromRoot(dynamic decoded) {
    List<dynamic>? rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map) {
      for (final key in const ['rehberler', 'items', 'data']) {
        final v = decoded[key];
        if (v is List) {
          rawList = v;
          break;
        }
      }
    }
    if (rawList == null) return const [];

    final out = <GuideItem>[];
    final seenIds = <String>{};
    for (final raw in rawList) {
      final item = tryParse(raw);
      if (item == null || !seenIds.add(item.id)) continue;
      out.add(item);
    }

    out.sort((a, b) {
      final p = a.oncelik.compareTo(b.oncelik);
      if (p != 0) return p;
      return b.guncellemeTarihi.compareTo(a.guncellemeTarihi);
    });
    return List<GuideItem>.unmodifiable(out);
  }

  static GuideItem? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    final id = _str(m['id']);
    final baslik = _str(m['baslik']);
    if (id.isEmpty || baslik.isEmpty) return null;

    final ozetRaw = m['ozetKutular'];
    final ozetKutular = <GuideFact>[];
    if (ozetRaw is List) {
      for (final entry in ozetRaw.take(4)) {
        if (entry is! Map) continue;
        final em = entry.map((k, v) => MapEntry(k.toString(), v));
        final etiket = _str(em['etiket']);
        final deger = _str(em['deger']);
        if (etiket.isNotEmpty && deger.isNotEmpty) {
          ozetKutular.add(GuideFact(etiket: etiket, deger: deger));
        }
      }
    }

    final maddeler = _stringList(m['maddeler']);
    final bagliIller = _stringList(m['bagliIller']);

    return GuideItem(
      id: id,
      kategori: GuideCategory.fromRaw(_str(m['kategori'])),
      baslik: baslik,
      altBaslik: _str(m['altBaslik']),
      rozet: _str(m['rozet']),
      ucretsizMi: m['ucretsizMi'] == true,
      ozetKutular: List<GuideFact>.unmodifiable(ozetKutular),
      maddeler: maddeler,
      resmiLink: _sanitizeHttpUrl(_str(m['resmiLink'])),
      bagliIller: bagliIller,
      guncellemeTarihi: _str(m['guncellemeTarihi']),
      aktif: m['aktif'] != false,
      yayinBaslangic: _parseDate(_str(m['yayinBaslangic'])),
      yayinBitis: _parseDate(_str(m['yayinBitis'])),
      oncelik: _parseInt(m['oncelik'], fallback: 100),
    );
  }

  static String _str(dynamic v) => v == null ? '' : v.toString().trim();

  static List<String> _stringList(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final v in raw) {
      final s = _str(v);
      if (s.isNotEmpty) out.add(s);
    }
    return List<String>.unmodifiable(out);
  }

  static int _parseInt(dynamic v, {required int fallback}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static DateTime? _parseDate(String raw) {
    if (raw.isEmpty) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      final mo = int.tryParse(match.group(2)!);
      final d = int.tryParse(match.group(3)!);
      if (y != null && mo != null && d != null) {
        return DateTime(y, mo, d);
      }
    }
    return DateTime.tryParse(raw);
  }

  static String _sanitizeHttpUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return '';
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return '';
    if (uri.host.isEmpty) return '';
    return trimmed;
  }
}
