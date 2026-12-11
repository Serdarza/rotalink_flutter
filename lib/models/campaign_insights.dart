import 'package:flutter/material.dart';

import 'campaign.dart';

/// Keşfet filtresindeki kamu personeli grupları.
enum CampaignAudience {
  teacher('Öğretmen', Icons.school_outlined, Color(0xFF2E7D32)),
  health('Sağlık', Icons.nightlight_outlined, Color(0xFFC62828)),
  police('Emniyet', Icons.local_police_outlined, Color(0xFF1565C0)),
  military('TSK', Icons.military_tech_outlined, Color(0xFF5D4037)),
  gendarmerie('Jandarma', Icons.shield_outlined, Color(0xFF33691E)),
  academic('Akademisyen', Icons.account_balance_outlined, Color(0xFF6A1B9A)),
  municipal('Belediye', Icons.location_city_outlined, Color(0xFFEF6C00)),
  publicGeneral('Tüm Kamu', Icons.badge_outlined, Color(0xFF007B8F));

  const CampaignAudience(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;

  static CampaignAudience? byName(String? name) {
    for (final a in values) {
      if (a.name == name) return a;
    }
    return null;
  }
}

/// Kampanya kartı/filtre için metinden türetilen bilgiler (veri şemasına alan eklemez).
class CampaignInsights {
  CampaignInsights._({
    required this.audiences,
    required this.isUnionOffer,
    required this.isFree,
    required this.maxDiscountPercent,
    required this.endDate,
    required this.createdAt,
  });

  /// Kampanyanın hitap ettiği gruplar. [CampaignAudience.publicGeneral] tüm kamu personelini kapsar.
  final Set<CampaignAudience> audiences;

  /// Kart rengi için en özel grup; yoksa tüm kamu.
  CampaignAudience get primaryAudience {
    for (final a in CampaignAudience.values) {
      if (a == CampaignAudience.publicGeneral) continue;
      if (audiences.contains(a)) return a;
    }
    return CampaignAudience.publicGeneral;
  }

  /// Sendika / konfederasyon üyelerine özel kampanya.
  final bool isUnionOffer;

  /// Başlık veya etikette açıkça ücretsiz/bedava olarak belirtilen fırsat.
  final bool isFree;
  final int? maxDiscountPercent;

  /// Bitiş günü (yerel tarih, saatsiz).
  final DateTime? endDate;
  final DateTime? createdAt;

  static final Expando<CampaignInsights> _cache = Expando<CampaignInsights>();

  static CampaignInsights of(Campaign c) =>
      _cache[c] ??= CampaignInsights._fromCampaign(c);

  /// Genel bir sendika etiketinden bu gruplara otomatik kapsam genişletilmez.
  static const Set<CampaignAudience> _unionNeedsExplicitAudience = {
    CampaignAudience.police,
    CampaignAudience.military,
    CampaignAudience.gendarmerie,
  };

  /// Kaynakta açıkça belirtilen kitle her zaman ilgili sekmede görünür.
  /// Genel kamu kampanyaları diğer gruplara da yayılır; genel sendika
  /// kampanyaları için bazı gruplarda açık kitle eşleşmesi gerekir.
  bool matches(CampaignAudience a) {
    if (audiences.contains(a)) return true;
    if (isUnionOffer && _unionNeedsExplicitAudience.contains(a)) return false;
    return audiences.contains(CampaignAudience.publicGeneral);
  }

  bool isNew(DateTime now) {
    final t = createdAt;
    if (t == null) return false;
    final diff = now.difference(t.toLocal());
    return !diff.isNegative && diff.inDays < 7;
  }

  /// Bitişe kalan gün (bugün = 0). Tarih yoksa null.
  int? daysLeft(DateTime now) {
    final end = endDate;
    if (end == null) return null;
    final today = DateTime(now.year, now.month, now.day);
    return end.difference(today).inDays;
  }

  factory CampaignInsights._fromCampaign(Campaign c) {
    final text = '${c.title}\n${c.summary}';
    return CampaignInsights._(
      audiences: _audiences(c),
      isUnionOffer: _unionPattern.hasMatch(
        foldTr('${c.organization}\n${c.title}'),
      ),
      isFree: _isFreeOffer(c),
      maxDiscountPercent: _maxDiscount(text),
      endDate: _endDate(text),
      createdAt: c.createdAt,
    );
  }

  // ---------------------------------------------------------------- kitle

  /// "Sendika", "Konfederasyon", "Kamu-Sen", "Eğitim Gücü Sen", "Hür Sen" …
  static final RegExp _unionPattern = RegExp(
    r'sendika|konfederasyon|[a-z][\s-]sen\b',
  );
  static final RegExp _freePositive = RegExp(r'\b(?:ucretsiz|bedava)\b');
  static final RegExp _freeNegated = RegExp(r'(?:ucretsiz|bedava)\s+degil');

  static bool _isFreeOffer(Campaign c) {
    final title = foldTr(c.title);
    if (_freeNegated.hasMatch(title)) return false;
    if (_freePositive.hasMatch(title)) return true;
    for (final tag in c.tags) {
      final t = foldTr(tag);
      if (_freeNegated.hasMatch(t)) return false;
      if (_freePositive.hasMatch(t)) return true;
    }
    return false;
  }

  static const Map<String, CampaignAudience> _tagMap = {
    'ogretmen': CampaignAudience.teacher,
    'saglik calisani': CampaignAudience.health,
    'hekim': CampaignAudience.health,
    'hemsire': CampaignAudience.health,
    'emniyet': CampaignAudience.police,
    'tsk': CampaignAudience.military,
    'jandarma': CampaignAudience.gendarmerie,
    'sahil guvenlik': CampaignAudience.gendarmerie,
    'akademisyen': CampaignAudience.academic,
    'belediye personeli': CampaignAudience.municipal,
    'kamu personeli': CampaignAudience.publicGeneral,
    'memur': CampaignAudience.publicGeneral,
    'kamu iscisi': CampaignAudience.publicGeneral,
  };

  static final Map<CampaignAudience, RegExp> _textPatterns = {
    CampaignAudience.teacher: RegExp(
      r'ogretmen|meb (personel|calisan|mensup)|milli egitim bakanligi(na bagli| personel)|egitim (calisan|personel)',
    ),
    CampaignAudience.health: RegExp(
      r'saglik (calisan|personel|mensup)|saglik bakanligi(nin)? (personel|calisan)|hekimlere|doktorlara|hemsire|tabip odasi',
    ),
    CampaignAudience.police: RegExp(r'\bpolis|\bemniyet\b|\begm\b'),
    CampaignAudience.military: RegExp(
      r'\btsk\b|silahli kuvvet|\basker|\bsubay|astsubay|msb (personel|calisan)|milli savunma bakanligi|\boyak\b',
    ),
    CampaignAudience.gendarmerie: RegExp(r'jandarma|sahil guvenlik'),
    CampaignAudience.academic: RegExp(
      r'akademisyen|ogretim (uye|gorevli|eleman)|universite (personel|calisan)',
    ),
    CampaignAudience.municipal: RegExp(
      r'belediye(si|leri)? (personel|calisan)|\bibb (personel|calisan)|zabita',
    ),
    CampaignAudience.publicGeneral: RegExp(
      r'kamu (personel|calisan|gorevli)|devlet memur|\bmemurlar|kamu isci',
    ),
  };

  static Set<CampaignAudience> _audiences(Campaign c) {
    if (c.isRotalinkPromotion) return const {};
    final fromTags = <CampaignAudience>{};
    for (final t in c.tags) {
      final a = _tagMap[foldTr(t)];
      if (a != null) fromTags.add(a);
    }
    // Otomatik kayıtlarda etiketler kaynaktan doğrulanmış kitleyi taşır; "diş hekimi" gibi
    // hizmet adlarının kitle sanılmaması için metne yalnızca etiket yoksa bakılır.
    if (fromTags.isNotEmpty) return fromTags;

    final title = foldTr(c.title);
    final fromTitle = {
      for (final e in _textPatterns.entries)
        if (e.value.hasMatch(title)) e.key,
    };
    if (fromTitle.isNotEmpty) return fromTitle;
    final body = foldTr(c.summary);
    return {
      for (final e in _textPatterns.entries)
        if (e.value.hasMatch(body)) e.key,
    };
  }

  // ---------------------------------------------------------------- indirim

  static final RegExp _pctBefore = RegExp(r'%\s?(\d{1,3})(?![\d\w])');
  static final RegExp _pctAfter = RegExp(r'(?<![\w.,])(\d{1,3})\s?%(?!\w)');

  static int? _maxDiscount(String text) {
    int? best;
    for (final re in [_pctBefore, _pctAfter]) {
      for (final m in re.allMatches(text)) {
        final v = int.tryParse(m.group(1)!);
        if (v != null && v > 0 && v <= 100 && (best == null || v > best)) {
          best = v;
        }
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- bitiş

  static const _months = {
    'ocak': 1,
    'subat': 2,
    'mart': 3,
    'nisan': 4,
    'mayis': 5,
    'haziran': 6,
    'temmuz': 7,
    'agustos': 8,
    'eylul': 9,
    'ekim': 10,
    'kasim': 11,
    'aralik': 12,
  };
  static final RegExp _numericDate = RegExp(
    r'\b(\d{1,2})[./](\d{1,2})[./](\d{4})\b',
  );
  static final RegExp _namedDate = RegExp(
    r'\b(\d{1,2})\s+(ocak|subat|mart|nisan|mayis|haziran|temmuz|agustos|eylul|ekim|kasim|aralik)\s+(\d{4})\b',
  );
  static final RegExp _endContext = RegExp(
    r'kadar|son gun|bitis|arasinda|gecerli|sona er',
  );

  /// Metinde bitiş bağlamı varsa geçen en geç tarih (ör. "31.12.2026 tarihine kadar").
  static DateTime? _endDate(String text) {
    final t = foldTr(text);
    if (!_endContext.hasMatch(t)) return null;
    DateTime? best;
    void consider(int d, int m, int y) {
      if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return;
      final dt = DateTime(y, m, d);
      if (dt.month != m) return;
      if (best == null || dt.isAfter(best!)) best = dt;
    }

    for (final m in _numericDate.allMatches(t)) {
      consider(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    }
    for (final m in _namedDate.allMatches(t)) {
      consider(
        int.parse(m.group(1)!),
        _months[m.group(2)!]!,
        int.parse(m.group(3)!),
      );
    }
    return best;
  }
}

/// Türkçe küçük harf + ASCII katlama ("Öğretmen" → "ogretmen").
String foldTr(String s) {
  const map = {
    'İ': 'i',
    'I': 'i',
    'ı': 'i',
    'Ç': 'c',
    'ç': 'c',
    'Ğ': 'g',
    'ğ': 'g',
    'Ö': 'o',
    'ö': 'o',
    'Ş': 's',
    'ş': 's',
    'Ü': 'u',
    'ü': 'u',
    'Â': 'a',
    'â': 'a',
    'Î': 'i',
    'î': 'i',
  };
  final b = StringBuffer();
  for (final ch in s.split('')) {
    b.write(map[ch] ?? ch.toLowerCase());
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
