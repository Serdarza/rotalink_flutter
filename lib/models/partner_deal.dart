import 'package:flutter/material.dart';

/// İş birliği kategorileri.
enum PartnerCategory {
  termal(
    key: 'termal',
    label: 'Termal Tesis',
    shortLabel: 'Termal',
    icon: Icons.hot_tub_rounded,
    accentColor: Color(0xFF0E7490),
  ),
  kayak(
    key: 'kayak',
    label: 'Kayak & Doğa',
    shortLabel: 'Kayak & Doğa',
    icon: Icons.downhill_skiing_rounded,
    accentColor: Color(0xFF2563EB),
  ),
  konaklama(
    key: 'konaklama',
    label: 'Otel & Konaklama',
    shortLabel: 'Konaklama',
    icon: Icons.hotel_rounded,
    accentColor: Color(0xFF0F766E),
  ),
  restoran(
    key: 'restoran',
    label: 'Restoran & Kafe',
    shortLabel: 'Restoran',
    icon: Icons.restaurant_rounded,
    accentColor: Color(0xFFEA580C),
  ),
  kamp(
    key: 'kamp',
    label: 'Kamp & Karavan',
    shortLabel: 'Kamp',
    icon: Icons.forest_rounded,
    accentColor: Color(0xFF15803D),
  ),
  diger(
    key: 'diger',
    label: 'Gezi & Aktivite',
    shortLabel: 'Gezi',
    icon: Icons.explore_rounded,
    accentColor: Color(0xFF7C3AED),
  );

  const PartnerCategory({
    required this.key,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.accentColor,
  });

  final String key;
  final String label;
  final String shortLabel;
  final IconData icon;
  final Color accentColor;

  static PartnerCategory fromJson(Object? raw) {
    final s = (raw?.toString() ?? '').trim().toLowerCase();
    for (final c in PartnerCategory.values) {
      if (c.key == s) return c;
    }
    return PartnerCategory.diger;
  }
}

/// Rotalink partner işletme kampanyası / vitrin kaydı (`isbirlikleri.json`).
class PartnerDeal {
  const PartnerDeal({
    required this.id,
    required this.isletmeAdi,
    required this.il,
    required this.ilce,
    required this.kategori,
    required this.indirimBaslik,
    required this.aciklama,
    required this.indirimKodu,
    required this.sartlar,
    required this.gorseller,
    required this.vitrinMi,
    this.listeSabitMi = false,
    this.yildizliMi = false,
    this.rozetMetni = '',
    required this.oncelik,
    required this.whatsapp,
    required this.telefon,
    required this.webUrl,
    required this.enlem,
    required this.boylam,
    required this.aktif,
    required this.yayinBaslangic,
    required this.yayinBitis,
    required this.guncellemeTarihi,
  });

  final String id;
  final String isletmeAdi;
  final String il;
  final String ilce;
  final PartnerCategory kategori;
  final String indirimBaslik;
  final String aciklama;
  final String indirimKodu;
  final List<String> sartlar;
  final List<String> gorseller;
  final bool vitrinMi;
  final bool listeSabitMi;
  final bool yildizliMi;
  final String rozetMetni;
  final int oncelik;
  final String whatsapp;
  final String telefon;
  final String webUrl;
  final double? enlem;
  final double? boylam;
  final bool aktif;
  final String yayinBaslangic;
  final String yayinBitis;
  final String guncellemeTarihi;

  String get locationLabel => ilce.isNotEmpty ? '$ilce, $il' : il;

  String? get primaryImageUrl => gorseller.isEmpty ? null : gorseller.first;

  String get effectiveStarBadge {
    if (rozetMetni.isNotEmpty) return rozetMetni;
    if (yildizliMi) return 'Öne Çıkan';
    return '';
  }

  bool get hasCoordinates =>
      enlem != null &&
      boylam != null &&
      enlem != 0 &&
      boylam != 0;

  /// Yayın başlangıç-bitiş aralığında ve `aktif: true` ise kullanıcıya gösterilir.
  /// Süresi dolan kampanyalar internet olmasa bile cihazda otomatik gizlenir.
  bool isVisibleAt(DateTime at) {
    if (!aktif) return false;
    final ymd = _toYmd(at);
    if (yayinBaslangic.isNotEmpty &&
        _isValidYmd(yayinBaslangic) &&
        ymd.compareTo(yayinBaslangic) < 0) {
      return false;
    }
    if (yayinBitis.isNotEmpty &&
        _isValidYmd(yayinBitis) &&
        ymd.compareTo(yayinBitis) > 0) {
      return false;
    }
    return true;
  }

  String? get sonGunLabel {
    if (!_isValidYmd(yayinBitis)) return null;
    final parts = yayinBitis.split('-');
    final m = int.tryParse(parts[1]) ?? 1;
    final d = int.tryParse(parts[2]) ?? 1;
    const months = [
      '',
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara',
    ];
    final month = m >= 1 && m <= 12 ? months[m] : parts[1];
    return '$d $month';
  }

  /// Türkiye telefon numarasını `https://wa.me/90...` biçimine çevirir.
  Uri? get whatsappUri {
    final normalized = _normalizeWhatsappDigits(whatsapp);
    if (normalized == null) return null;
    final codePart = indirimKodu.isNotEmpty ? ' (Kod: $indirimKodu)' : '';
    final msg =
        'Merhaba, Rotalink uygulamasındaki "$indirimBaslik"$codePart fırsatınız hakkında bilgi almak istiyorum.';
    return Uri.parse(
      'https://wa.me/$normalized?text=${Uri.encodeComponent(msg)}',
    );
  }

  Uri? get phoneTelUri {
    final cleaned = telefon.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.length < 7) return null;
    return Uri.parse('tel:$cleaned');
  }

  Uri? get safeWebUri {
    if (webUrl.isEmpty) return null;
    final u = Uri.tryParse(webUrl);
    if (u == null) return null;
    if (u.scheme != 'https' && u.scheme != 'http') return null;
    return u;
  }

  static PartnerDeal? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['id']);
    final isletmeAdi = _str(raw['isletmeAdi']);
    final il = _str(raw['il']);
    final indirimBaslik = _str(raw['indirimBaslik']);
    if (id.isEmpty || isletmeAdi.isEmpty || il.isEmpty || indirimBaslik.isEmpty) {
      return null;
    }

    final gorseller = _strList(raw['gorseller']).where((u) {
      final parsed = Uri.tryParse(u);
      return parsed != null &&
          (parsed.scheme == 'https' || parsed.scheme == 'http');
    }).toList(growable: false);

    return PartnerDeal(
      id: id,
      isletmeAdi: isletmeAdi,
      il: il,
      ilce: _str(raw['ilce']),
      kategori: PartnerCategory.fromJson(raw['kategori']),
      indirimBaslik: indirimBaslik,
      aciklama: _str(raw['aciklama']),
      indirimKodu: _str(raw['indirimKodu']).toUpperCase(),
      sartlar: _strList(raw['sartlar']),
      gorseller: gorseller,
      vitrinMi: raw['vitrinMi'] == true,
      listeSabitMi: raw['listeSabitMi'] == true,
      yildizliMi: raw['yildizliMi'] == true,
      rozetMetni: _str(raw['rozetMetni']),
      oncelik: _int(raw['oncelik'], fallback: 10),
      whatsapp: _str(raw['whatsapp']),
      telefon: _str(raw['telefon']),
      webUrl: _str(raw['webUrl']),
      enlem: _double(raw['enlem']),
      boylam: _double(raw['boylam']),
      aktif: raw['aktif'] == null ? true : raw['aktif'] == true,
      yayinBaslangic: _str(raw['yayinBaslangic']),
      yayinBitis: _str(raw['yayinBitis']),
      guncellemeTarihi: _str(raw['guncellemeTarihi']),
    );
  }

  static List<PartnerDeal> parseListFromRoot(Object? decoded) {
    final List<Object?>? rawList;
    if (decoded is Map && decoded['isbirlikleri'] is List) {
      rawList = (decoded['isbirlikleri'] as List).cast<Object?>();
    } else if (decoded is List) {
      rawList = decoded.cast<Object?>();
    } else {
      return const [];
    }

    final seen = <String>{};
    final out = <PartnerDeal>[];
    for (final row in rawList) {
      final item = tryFromJson(row);
      if (item == null || !seen.add(item.id)) continue;
      out.add(item);
    }

    out.sort((a, b) {
      if (a.listeSabitMi != b.listeSabitMi) return a.listeSabitMi ? -1 : 1;
      if (a.vitrinMi != b.vitrinMi) return a.vitrinMi ? -1 : 1;
      if (a.yildizliMi != b.yildizliMi) return a.yildizliMi ? -1 : 1;
      final prio = a.oncelik.compareTo(b.oncelik);
      if (prio != 0) return prio;
      return b.guncellemeTarihi.compareTo(a.guncellemeTarihi);
    });
    return List<PartnerDeal>.unmodifiable(out);
  }

  static String _str(Object? v) => (v?.toString() ?? '').trim();

  static List<String> _strList(Object? v) {
    if (v is! List) return const [];
    return v
        .map((e) => (e?.toString() ?? '').trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  static int _int(Object? v, {int fallback = 10}) {
    if (v is num) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  static double? _double(Object? v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim().replaceAll(',', '.'));
  }

  static bool _isValidYmd(String s) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);

  static String _toYmd(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static String? _normalizeWhatsappDigits(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = '90${digits.substring(1)}';
    } else if (digits.length == 10 && digits.startsWith('5')) {
      digits = '90$digits';
    }
    return digits.length >= 10 ? digits : null;
  }
}
