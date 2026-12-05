import 'package:intl/intl.dart';

import '../constants/facility_stay_rules.dart';
import '../data/applicant_profile_store.dart';
import '../models/misafirhane.dart';
import '../utils/search_normalize.dart';

class ReservationRequestDraft {
  const ReservationRequestDraft({
    required this.checkIn,
    required this.checkOut,
    required this.adults,
    this.children = 0,
    required this.profile,
    this.note = '',
  });

  final DateTime checkIn;
  final DateTime checkOut;
  final int adults;
  final int children;
  final ApplicantProfile profile;
  final String note;

  int get nights {
    final diff = checkOut.difference(checkIn).inDays;
    return diff < 1 ? 1 : diff;
  }
}

/// Tesis tipine ve [FacilityStayRules] bilgisine göre resmî e-posta,
/// WhatsApp/dilekçe metni ve telefon kontrol listesi üretir.
abstract final class ReservationMessageBuilder {
  static String _formatDate(DateTime dt) => DateFormat('dd.MM.yyyy').format(dt);

  static String buildEmailSubject(
    Misafirhane facility,
    ReservationRequestDraft draft,
  ) {
    final name = facility.isim.trim().isEmpty
        ? 'Misafirhane'
        : facility.isim.trim();
    return 'Konaklama / Rezervasyon Talebi (${_formatDate(draft.checkIn)} - ${_formatDate(draft.checkOut)}) — $name';
  }

  static String buildEmailBody(
    Misafirhane facility,
    ReservationRequestDraft draft,
  ) {
    final facilityTitle = facility.isim.trim().isEmpty
        ? 'İlgili Tesis'
        : facility.isim.trim();
    final guestLine = draft.children > 0
        ? '${draft.adults} yetişkin, ${draft.children} çocuk'
        : '${draft.adults} yetişkin';
    final statusLine = draft.profile.kurumAdi.trim().isNotEmpty
        ? '${draft.profile.statu.label} (${draft.profile.kurumAdi.trim()})'
        : draft.profile.statu.label;
    final adSoyad = draft.profile.adSoyad.trim().isEmpty
        ? '[Ad Soyad]'
        : draft.profile.adSoyad.trim();
    final telefon = draft.profile.telefon.trim().isEmpty
        ? '[Telefon]'
        : draft.profile.telefon.trim();

    final buf = StringBuffer()
      ..writeln('$facilityTitle Müdürlüğüne,')
      ..writeln()
      ..writeln(
        '${_formatDate(draft.checkIn)} giriş, ${_formatDate(draft.checkOut)} çıkış '
        '(${draft.nights} gece) tarihleri arasında $guestLine için tesisinizde '
        'konaklama / rezervasyon imkânı olup olmadığını öğrenmek ve uygunsa ön '
        'rezervasyon oluşturmak istiyorum.',
      )
      ..writeln()
      ..writeln('Başvuru Bilgileri:')
      ..writeln('- Ad Soyad: $adSoyad')
      ..writeln('- Statü / Kurum: $statusLine')
      ..writeln('- İletişim Telefonu: $telefon');
    if (draft.note.trim().isNotEmpty) {
      buf.writeln('- Ek Not: ${draft.note.trim()}');
    }
    buf
      ..writeln()
      ..writeln(
        'Müsaitlik, güncel gecelik ücret ve varsa gerekli belgeler '
        'hakkında geri dönüşünüzü rica eder, iyi çalışmalar dilerim.',
      )
      ..writeln()
      ..writeln('Saygılarımla,')
      ..writeln(adSoyad);
    return buf.toString().trim();
  }

  static String buildQuickText(
    Misafirhane facility,
    ReservationRequestDraft draft,
  ) {
    final name = facility.isim.trim().isEmpty
        ? 'tesisiniz'
        : facility.isim.trim();
    final guestLine = draft.children > 0
        ? '${draft.adults} yetişkin, ${draft.children} çocuk'
        : '${draft.adults} yetişkin';
    final statusLine = draft.profile.kurumAdi.trim().isNotEmpty
        ? '${draft.profile.statu.label} (${draft.profile.kurumAdi.trim()})'
        : draft.profile.statu.label;
    final adSoyad = draft.profile.adSoyad.trim();
    final telefon = draft.profile.telefon.trim();

    final parts = <String>[
      'Merhaba, $name için ${_formatDate(draft.checkIn)} - ${_formatDate(draft.checkOut)} '
          '(${draft.nights} gece) tarihlerinde $guestLine konaklama müsaitliği ve '
          'güncel ücret bilgisini öğrenebilir miyim?',
      'Statü: $statusLine.',
      if (adSoyad.isNotEmpty) 'Ad Soyad: $adSoyad.',
      if (telefon.isNotEmpty) 'Tel: $telefon.',
      if (draft.note.trim().isNotEmpty) 'Not: ${draft.note.trim()}',
    ];
    return parts.join(' ');
  }

  static Uri buildMailtoUri(
    Misafirhane facility,
    ReservationRequestDraft draft,
  ) {
    final subject = buildEmailSubject(facility, draft);
    final body = buildEmailBody(facility, draft);
    final query =
        'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}';
    return Uri(
      scheme: 'mailto',
      path: facility.contactEmails.join(','),
      query: query,
    );
  }

  /// Online rezervasyonu olmayan ve cep telefonu bulunan tesis için WhatsApp mesaj linki.
  static Uri buildWhatsAppUri(
    Misafirhane facility,
    ReservationRequestDraft draft,
  ) {
    final e164 = facility.whatsAppPhoneE164 ?? '';
    final text = buildEmailBody(facility, draft);
    return Uri.parse('https://wa.me/$e164?text=${Uri.encodeComponent(text)}');
  }

  /// Online rezervasyona gitmeden önce gösterilen kısa özet metni.
  static String buildOnlinePrecheckSummary(
    Misafirhane facility,
    ApplicantStatus status,
  ) {
    final rule = FacilityStayRules.forFacility(facility);
    final price = _priceForStatus(facility, status);
    final eligibility = _eligibilityNote(rule, status);
    final pricePart = price != null
        ? '${status.label} için tahmini gecelik tutar: $price'
        : 'Güncel tarife tesisin resmi sayfasında görüntülenir';
    return '$pricePart · $eligibility';
  }

  static String? _priceForStatus(Misafirhane f, ApplicantStatus status) {
    switch (status) {
      case ApplicantStatus.kurumPersoneli:
        return _nonEmpty(f.fiyatKurumPersoneli) ??
            _nonEmpty(f.fiyatKamuPersoneli);
      case ApplicantStatus.kamuPersoneli:
        return _nonEmpty(f.fiyatKamuPersoneli) ?? _nonEmpty(f.fiyatSivil);
      case ApplicantStatus.sivil:
        return _nonEmpty(f.fiyatSivil);
    }
  }

  static String? _nonEmpty(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  static String _eligibilityNote(FacilityStayRule rule, ApplicantStatus status) {
    final access = _accessFromRule(rule, status);
    if (status == ApplicantStatus.sivil) {
      return switch (access) {
        StayAccess.allowed => 'Kurallara göre sivil konaklamaya açık.',
        StayAccess.conditional => 'Sivil konaklama yer durumuna / şarta bağlı.',
        StayAccess.notAllowed =>
          'Genel kuralda sivil kabul edilmez; kurum teyidi gerekir.',
      };
    }
    return switch (access) {
      StayAccess.allowed =>
        'Kurallara göre öncelikli / kamu statüsünde başvurabilirsiniz.',
      StayAccess.conditional =>
        'Konaklama yer durumuna / kurum onayına bağlıdır.',
      StayAccess.notAllowed =>
        'Bu tesiste ${status.label.toLowerCase()} kabul edilmez.',
    };
  }

  /// Seçili statü için tesisin konaklama kuralı grubunu döndürür.
  static StayGroup? stayGroupFor(Misafirhane facility, ApplicantStatus status) {
    final rule = FacilityStayRules.forFacility(facility);
    if (rule.groups.isEmpty) return null;
    switch (status) {
      case ApplicantStatus.kurumPersoneli:
        return rule.groups.first;
      case ApplicantStatus.kamuPersoneli:
        for (final g in rule.groups) {
          if (normalizeForSearch(g.title).contains('kamu')) return g;
        }
        return rule.groups.length >= 2 ? rule.groups[1] : rule.groups.first;
      case ApplicantStatus.sivil:
        for (final g in rule.groups) {
          if (normalizeForSearch(g.title).contains('sivil')) return g;
        }
        return StayGroup('Sivil vatandaşlar', '', rule.civilAccess);
    }
  }

  static StayAccess _accessFromRule(
    FacilityStayRule rule,
    ApplicantStatus status,
  ) {
    if (status == ApplicantStatus.sivil) return rule.civilAccess;
    if (rule.groups.isEmpty) return StayAccess.allowed;
    if (status == ApplicantStatus.kurumPersoneli) {
      return rule.groups.first.access;
    }
    for (final g in rule.groups) {
      if (normalizeForSearch(g.title).contains('kamu')) return g.access;
    }
    return rule.groups.length >= 2
        ? rule.groups[1].access
        : rule.groups.first.access;
  }

  /// Seçili statünün bu tesiste konaklama izni (`allowed`, `conditional`, `notAllowed`).
  static StayAccess accessForStatus(
    Misafirhane facility,
    ApplicantStatus status,
  ) => _accessFromRule(FacilityStayRules.forFacility(facility), status);

  /// Tesiste en az bir grubun konaklayabildiğini gösterir (`Giresun Polisevi` gibi konaklamasızları dışlar).
  static bool hasAnyStayAllowed(Misafirhane facility) =>
      FacilityStayRules.forFacility(
        facility,
      ).groups.any((g) => g.access != StayAccess.notAllowed);

  /// Kart üzerinde gösterilecek tek satırlık konaklama uygunluk özeti.
  static String cardEligibilitySummary(Misafirhane facility) {
    final rule = FacilityStayRules.forFacility(facility);
    if (rule.civilAccess == StayAccess.notAllowed) {
      final kamuAccess = _accessFromRule(rule, ApplicantStatus.kamuPersoneli);
      if (kamuAccess == StayAccess.notAllowed) {
        return 'Yalnızca kurum personeli konaklayabilir · Sivil kabul edilmez';
      }
      return 'Yalnızca kamu / kurum personeli · Sivil konaklayamaz';
    }
    if (rule.civilAccess == StayAccess.conditional) {
      return 'Sivil konaklama şarta / referansa bağlıdır';
    }
    return 'Kurum, kamu ve sivil başvuruya açık';
  }

  /// Telefonla ararken sorulacak kısa kontrol listesi.
  static List<String> phoneChecklist(Misafirhane facility) {
    final tip = normalizeForSearch(facility.tip);
    final items = <String>[
      'Giriş–çıkış tarihlerinde boş oda ve rezervasyonun kaç gün önceden açıldığı',
      'Kurum / kamu / sivil statüsüne göre güncel gecelik tutar ve kahvaltı durumu',
      'Girişte istenen belgeler (kurum kimliği, görev belgesi veya referans)',
    ];
    if (tip.contains('ogretmen') || tip.contains('uygulama')) {
      items.add('Ön ödeme / kapora ve iptal süresi şartları');
    } else if (tip.contains('polis') || tip.contains('ordu')) {
      items.add('Referans / refakatçi kuralı ve kimlik bildirim süreci');
    }
    return items;
  }
}
