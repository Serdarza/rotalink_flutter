import 'facility_price_entry.dart';

/// Kotlin `Misafirhane` ile aynı alanlar; JSON anahtarları esnek okunur.
///
/// Fiyat / görsel / adres-ilçe ana tesis JSON'undan ayrı overlay dosyalarından
/// [il]+[isim] ile gelir.
class Misafirhane {
  const Misafirhane({
    required this.isim,
    required this.il,
    required this.adres,
    required this.telefon,
    this.telefon2 = '',
    required this.latitude,
    required this.longitude,
    required this.tip,
    this.ilce = '',
    this.hasFiyatBilgisi = false,
    this.fiyatSivil,
    this.fiyatKamuPersoneli,
    this.fiyatKurumPersoneli,
    this.fiyatSivilDefined = false,
    this.fiyatKamuDefined = false,
    this.fiyatKurumDefined = false,
    this.imageUrls = const [],
    this.fiyatKaydi,
    this.eposta = '',
    this.eposta2 = '',
    this.rezervasyonUrl = '',
    this.whatsapp = '',
  });

  final String isim;
  final String il;
  final String adres;
  final String telefon;
  final String telefon2;

  /// Eski birleşik kayıtları ve ayrı ikinci numarayı aynı şekilde okur.
  List<String> get telefonNumaralari {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in [telefon, telefon2]) {
      for (final part in raw.split(
        RegExp(r'\s*(?:/|;|\||\n|\bve\b)\s*', caseSensitive: false),
      )) {
        final value = part.trim();
        final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.length < 7 || digits.length > 15) continue;
        if (seen.add(digits)) result.add(value);
      }
    }
    return result;
  }

  final double latitude;
  final double longitude;
  final String tip;

  /// İlçe — `tesisler_adres.json` veya master.
  final String ilce;

  /// `fiyatlar.json` eşleşmesinde fiyat alanlarından en az biri tanımlıysa true.
  final bool hasFiyatBilgisi;

  /// Tanımlı ve `null` → "Kalamaz"; string → fiyat metni.
  final String? fiyatSivil;
  final String? fiyatKamuPersoneli;
  final String? fiyatKurumPersoneli;

  final bool fiyatSivilDefined;
  final bool fiyatKamuDefined;
  final bool fiyatKurumDefined;

  /// Eşleşen iyatlar.json kaydı (kaynak, geçerlilik, detaylı tarife).
  final FacilityPriceEntry? fiyatKaydi;

  /// `tesisler_gorseller.json` — en fazla 3 URL.
  final List<String> imageUrls;

  /// `tesisler_rezervasyon.json` veya master — tesise ait kurumsal e-posta.
  final String eposta;

  /// `tesisler_rezervasyon.json` — doğrudan resepsiyon / 2. e-posta (varsa).
  final String eposta2;

  /// `tesisler_rezervasyon.json` veya master — resmi online rezervasyon URL'si.
  final String rezervasyonUrl;

  /// `tesisler_rezervasyon.json` veya master — resmi WhatsApp / mobil rezervasyon numarası.
  final String whatsapp;

  bool get hasOnlineReservation => rezervasyonUrl.trim().isNotEmpty;

  /// Tekil ve boş olmayan iletişim e-posta listesi (en fazla 2 adres).
  List<String> get contactEmails {
    final out = <String>[];
    final first = eposta.trim();
    final second = eposta2.trim();
    if (first.isNotEmpty) out.add(first);
    if (second.isNotEmpty && second.toLowerCase() != first.toLowerCase()) {
      out.add(second);
    }
    return out;
  }

  bool get hasContactEmail => contactEmails.isNotEmpty;

  /// Türkiye GSM numarasını `905XXXXXXXXX` biçiminde döndürür; sabit hat/geçersizse null.
  /// Birden fazla numara tek alanda yazılmışsa (`/`, `,`, `;`, boşluk) içinden GSM'i seçer.
  static String? parseTurkishMobileE164(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    for (final segment in trimmed.split(RegExp(r'[/,;|\n]+'))) {
      final direct = _normalizeSingleTurkishMobile(segment);
      if (direct != null) return direct;
    }
    final multiMatch = RegExp(
      r'(?:^|[^\d])((?:\+?90|0090|0)?\s*\(?5\d{2}\)?[\s\-\.]*\d{3}[\s\-\.]*\d{2}[\s\-\.]*\d{2})(?=$|[^\d])',
    ).firstMatch(trimmed);
    if (multiMatch != null) {
      return _normalizeSingleTurkishMobile(multiMatch.group(1) ?? '');
    }
    return null;
  }

  static String? _normalizeSingleTurkishMobile(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00905') && digits.length == 14) {
      return digits.substring(2);
    }
    if (digits.startsWith('905') && digits.length == 12) {
      return digits;
    }
    if (digits.startsWith('05') && digits.length == 11) {
      return '9$digits';
    }
    if (digits.startsWith('5') && digits.length == 10) {
      return '90$digits';
    }
    return null;
  }

  /// Online rezervasyonu olmayan tesis için WhatsApp'a uygun cep numarası (`905XXXXXXXXX`).
  String? get whatsAppPhoneE164 =>
      parseTurkishMobileE164(whatsapp) ??
      parseTurkishMobileE164(telefon) ??
      parseTurkishMobileE164(telefon2);

  /// Online rezervasyon yoksa ve tesisin geçerli cep numarası varsa WhatsApp başvurusu sunulur.
  bool get hasWhatsAppReservation =>
      !hasOnlineReservation && whatsAppPhoneE164 != null;

  /// Ekranda gösterim için `05XX XXX XX XX` biçimli cep numarası.
  String? get displayMobilePhone {
    final e164 = whatsAppPhoneE164;
    if (e164 == null || e164.length != 12) return null;
    final local = '0${e164.substring(2)}';
    return '${local.substring(0, 4)} ${local.substring(4, 7)} '
        '${local.substring(7, 9)} ${local.substring(9, 11)}';
  }

  String get stableFacilityId => '$il\u0001$isim';

  /// Kotlin `MisafirhaneAdapter` eşlemesi: `isim` + `il`.
  bool sameFavoriteIdentity(Misafirhane other) =>
      isim.trim() == other.isim.trim() && il.trim() == other.il.trim();

  Misafirhane copyWithoutPrices() => Misafirhane(
        isim: isim,
        il: il,
        ilce: ilce,
        adres: adres,
        telefon: telefon,
        telefon2: telefon2,
        latitude: latitude,
        longitude: longitude,
        tip: tip,
        imageUrls: imageUrls,
        eposta: eposta,
        eposta2: eposta2,
        rezervasyonUrl: rezervasyonUrl,
        whatsapp: whatsapp,
      );

  Misafirhane copyWithPriceEntry(FacilityPriceEntry e) => Misafirhane(
        isim: isim,
        il: il,
        ilce: ilce,
        adres: adres,
        telefon: telefon,
        telefon2: telefon2,
        latitude: latitude,
        longitude: longitude,
        tip: tip,
        hasFiyatBilgisi: e.hasFiyatBilgisi,
        fiyatSivil: e.fiyatSivil,
        fiyatKamuPersoneli: e.fiyatKamuPersoneli,
        fiyatKurumPersoneli: e.fiyatKurumPersoneli,
        fiyatSivilDefined: e.fiyatSivilDefined,
        fiyatKamuDefined: e.fiyatKamuDefined,
        fiyatKurumDefined: e.fiyatKurumDefined,
        imageUrls: imageUrls,
        fiyatKaydi: e,
        eposta: eposta,
        eposta2: eposta2,
        rezervasyonUrl: rezervasyonUrl,
        whatsapp: whatsapp,
      );

  Misafirhane copyWithImageUrls(List<String> urls) => Misafirhane(
        isim: isim,
        il: il,
        ilce: ilce,
        adres: adres,
        telefon: telefon,
        telefon2: telefon2,
        latitude: latitude,
        longitude: longitude,
        tip: tip,
        hasFiyatBilgisi: hasFiyatBilgisi,
        fiyatSivil: fiyatSivil,
        fiyatKamuPersoneli: fiyatKamuPersoneli,
        fiyatKurumPersoneli: fiyatKurumPersoneli,
        fiyatSivilDefined: fiyatSivilDefined,
        fiyatKamuDefined: fiyatKamuDefined,
        fiyatKurumDefined: fiyatKurumDefined,
        imageUrls: List<String>.unmodifiable(urls.take(3)),
        fiyatKaydi: fiyatKaydi,
        eposta: eposta,
        eposta2: eposta2,
        rezervasyonUrl: rezervasyonUrl,
        whatsapp: whatsapp,
      );

  Misafirhane copyWithAddress({String? adres, String? ilce}) => Misafirhane(
        isim: isim,
        il: il,
        ilce: (ilce ?? this.ilce).trim(),
        adres: (adres ?? this.adres).trim(),
        telefon: telefon,
        telefon2: telefon2,
        latitude: latitude,
        longitude: longitude,
        tip: tip,
        hasFiyatBilgisi: hasFiyatBilgisi,
        fiyatSivil: fiyatSivil,
        fiyatKamuPersoneli: fiyatKamuPersoneli,
        fiyatKurumPersoneli: fiyatKurumPersoneli,
        fiyatSivilDefined: fiyatSivilDefined,
        fiyatKamuDefined: fiyatKamuDefined,
        fiyatKurumDefined: fiyatKurumDefined,
        imageUrls: imageUrls,
        fiyatKaydi: fiyatKaydi,
        eposta: eposta,
        eposta2: eposta2,
        rezervasyonUrl: rezervasyonUrl,
        whatsapp: whatsapp,
      );

  Misafirhane copyWithReservation({
    String? eposta,
    String? eposta2,
    String? rezervasyonUrl,
    String? whatsapp,
  }) =>
      Misafirhane(
        isim: isim,
        il: il,
        ilce: ilce,
        adres: adres,
        telefon: telefon,
        telefon2: telefon2,
        latitude: latitude,
        longitude: longitude,
        tip: tip,
        hasFiyatBilgisi: hasFiyatBilgisi,
        fiyatSivil: fiyatSivil,
        fiyatKamuPersoneli: fiyatKamuPersoneli,
        fiyatKurumPersoneli: fiyatKurumPersoneli,
        fiyatSivilDefined: fiyatSivilDefined,
        fiyatKamuDefined: fiyatKamuDefined,
        fiyatKurumDefined: fiyatKurumDefined,
        imageUrls: imageUrls,
        fiyatKaydi: fiyatKaydi,
        eposta: (eposta ?? this.eposta).trim(),
        eposta2: (eposta2 ?? this.eposta2).trim(),
        rezervasyonUrl: (rezervasyonUrl ?? this.rezervasyonUrl).trim(),
        whatsapp: (whatsapp ?? this.whatsapp).trim(),
      );

  /// Yerel depolama (`favorites` prefs) için düz JSON.
  Map<String, dynamic> toJson() => {
        'isim': isim,
        'il': il,
        'ilce': ilce,
        'adres': adres,
        'telefon': telefon,
        if (telefon2.isNotEmpty) 'telefon2': telefon2,
        'latitude': latitude,
        'longitude': longitude,
        'tip': tip,
        if (eposta.isNotEmpty) 'eposta': eposta,
        if (eposta2.isNotEmpty) 'eposta2': eposta2,
        if (rezervasyonUrl.isNotEmpty) 'rezervasyonUrl': rezervasyonUrl,
        if (whatsapp.isNotEmpty) 'whatsapp': whatsapp,
      };

  static Misafirhane? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    final isim = _str(m, const ['isim', 'tesis_adi', 'name', 'title']);
    final il = _str(m, const ['il', 'il_adi', 'province', 'sehir']);
    final adres = _str(m, const ['adres', 'adres_bilgisi', 'address']);
    final telefon = _str(m, const [
      'telefon',
      'phone',
      'tel',
      'telefon_no',
      'numara1',
    ]);
    final telefon2 = _str(m, const [
      'telefon2',
      'telefon_2',
      'phone2',
      'secondary_phone',
      'numara2',
    ]);
    final lat = _dbl(m, const ['latitude', 'enlem', 'lat']);
    final lon = _dbl(m, const ['longitude', 'boylam', 'lng', 'lon']);
    final tip = _str(m, const ['tip', 'tesis_tipi', 'type', 'facility_type']);
    final ilce = _str(m, const ['ilce', 'ilce_adi', 'district', 'ilçe']);
    final eposta = _str(m, const ['eposta', 'e_posta', 'email', 'mail']);
    final eposta2 = _str(m, const [
      'eposta2',
      'e_posta_2',
      'email2',
      'resepsiyon_eposta',
    ]);
    final rezervasyonUrl = _str(m, const [
      'rezervasyonUrl',
      'rezervasyon_url',
      'reservation_url',
      'online_rezervasyon',
    ]);
    final whatsapp = _str(m, const [
      'whatsapp',
      'whatsapp_tel',
      'whatsapp_phone',
    ]);
    if (isim.isEmpty && il.isEmpty) return null;

    return Misafirhane(
      isim: isim,
      il: il,
      ilce: ilce,
      adres: adres,
      telefon: telefon,
      telefon2: telefon2,
      latitude: lat,
      longitude: lon,
      tip: tip,
      eposta: eposta,
      eposta2: eposta2,
      rezervasyonUrl: rezervasyonUrl,
      whatsapp: whatsapp,
    );
  }

  static String _str(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null) {
        final s = v.toString().trim();
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  static double _dbl(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v == null) continue;
      if (v is num) return v.toDouble();
      final p = double.tryParse(v.toString().replaceAll(',', '.'));
      if (p != null) return p;
    }
    return 0;
  }
}
