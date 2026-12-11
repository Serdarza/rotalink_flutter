import 'package:flutter_test/flutter_test.dart';
import 'package:rotalink_flutter/models/campaign.dart';
import 'package:rotalink_flutter/models/campaign_insights.dart';

Campaign _c(Map<String, dynamic> m) => Campaign.fromJson(m, index: 0);

void main() {
  test('tags from the collector decide the audience', () {
    final c = _c({
      'baslik': 'Candent: Öğretmenlere Özel %50\'ye Varan İndirim',
      'aciklama':
          'Diş hekimi muayenesinde %20, implantta %50 indirim. Kampanya 31.12.2026 tarihine kadar geçerlidir.',
      'etiketler': ['Öğretmen'],
      'tarih': '2026-09-27T00:00:00Z',
    });
    final i = CampaignInsights.of(c);
    expect(i.audiences, {CampaignAudience.teacher});
    expect(i.matches(CampaignAudience.health), isFalse);
    expect(i.maxDiscountPercent, 50);
    expect(i.endDate, DateTime(2026, 12, 31));
    expect(i.daysLeft(DateTime(2026, 12, 28, 15)), 3);
  });

  test('legacy records without tags use the title', () {
    final c = _c({
      'baslik': 'Magnet Hastanelerinde MEB Personeline Sağlık İndirimi',
      'aciklama': 'Sağlık hizmetlerinde indirim.',
    });
    expect(CampaignInsights.of(c).audiences, {CampaignAudience.teacher});
  });

  test('general public-employee campaigns appear in every group', () {
    final c = _c({
      'baslik': 'Kamu Personeline Özel Kasko %20 İndirim',
      'aciklama': '',
    });
    final i = CampaignInsights.of(c);
    expect(i.matches(CampaignAudience.police), isTrue);
    expect(i.matches(CampaignAudience.teacher), isTrue);
  });

  test('multiple groups and named-month dates', () {
    final c = _c({
      'baslik': 'Skyes: Polis ve Sağlık Çalışanlarına Özel %10 İndirim',
      'aciklama': 'Geçerlilik: 7 Kasım – 31 Aralık 2026 tarihleri arasında.',
    });
    final i = CampaignInsights.of(c);
    expect(
      i.audiences,
      containsAll([CampaignAudience.police, CampaignAudience.health]),
    );
    expect(i.endDate, DateTime(2026, 12, 31));
  });

  test('url escapes are not discounts and no date means no end', () {
    final c = _c({
      'baslik': 'Öğretmen kampanyası',
      'aciklama': 'https://x.tr/a%3Ab sayfası',
    });
    final i = CampaignInsights.of(c);
    expect(i.maxDiscountPercent, isNull);
    expect(i.endDate, isNull);
    expect(i.daysLeft(DateTime(2026, 1, 1)), isNull);
  });

  test('general union offers do not override an explicit audience', () {
    final kamuSen = CampaignInsights.of(
      _c({
        'kurum': 'Türkiye Kamu-Sen',
        'baslik':
            'Digiturk: Kurumsal İndirim – Türkiye Kamu-Sen Üyelerine Özel',
        'etiketler': ['Kamu Personeli'],
      }),
    );
    expect(kamuSen.isUnionOffer, isTrue);
    expect(kamuSen.matches(CampaignAudience.teacher), isTrue);
    expect(kamuSen.matches(CampaignAudience.police), isFalse);
    expect(kamuSen.matches(CampaignAudience.military), isFalse);
    expect(kamuSen.matches(CampaignAudience.gendarmerie), isFalse);

    final ets = CampaignInsights.of(
      _c({
        'kurum': 'Emniyet Teşkilatı Sendikası',
        'baslik': 'Anaokulu İndirim Anlaşması',
        'etiketler': ['Emniyet'],
      }),
    );
    expect(ets.matches(CampaignAudience.police), isTrue);
    expect(ets.matches(CampaignAudience.military), isFalse);
    expect(ets.matches(CampaignAudience.gendarmerie), isFalse);

    final egitimGucu = CampaignInsights.of(
      _c({
        'kurum': 'Eğitim Gücü Sen',
        'baslik': 'Sara Dil Kursu ile Üyelerimize Özel İndirim',
        'etiketler': ['Öğretmen'],
      }),
    );
    expect(egitimGucu.isUnionOffer, isTrue);
    expect(egitimGucu.matches(CampaignAudience.teacher), isTrue);

    final ptt = CampaignInsights.of(
      _c({
        'baslik': 'TSK, Jandarma ve Emniyet Mensuplarına PTT Kargo indirimi!',
        'aciklama': '',
      }),
    );
    expect(ptt.isUnionOffer, isFalse);
    expect(ptt.matches(CampaignAudience.police), isTrue);
    expect(ptt.matches(CampaignAudience.military), isTrue);
  });

  test('every collector audience tag appears in its own tab', () {
    const tags = {
      'Öğretmen': CampaignAudience.teacher,
      'Sağlık Çalışanı': CampaignAudience.health,
      'Hekim': CampaignAudience.health,
      'Hemşire': CampaignAudience.health,
      'Emniyet': CampaignAudience.police,
      'TSK': CampaignAudience.military,
      'Jandarma': CampaignAudience.gendarmerie,
      'Sahil Güvenlik': CampaignAudience.gendarmerie,
      'Akademisyen': CampaignAudience.academic,
      'Belediye Personeli': CampaignAudience.municipal,
      'Kamu Personeli': CampaignAudience.publicGeneral,
      'Memur': CampaignAudience.publicGeneral,
      'Kamu İşçisi': CampaignAudience.publicGeneral,
    };
    for (final entry in tags.entries) {
      final insights = CampaignInsights.of(
        _c({
          'kurum': 'Örnek Sendika',
          'baslik': 'Üyelerimize özel indirim anlaşması',
          'etiketler': [entry.key],
        }),
      );
      expect(insights.audiences, {entry.value}, reason: entry.key);
      expect(insights.matches(entry.value), isTrue, reason: entry.key);
    }
  });

  test('legacy bare Emniyet and EGM titles match the police tab', () {
    for (final title in [
      "TSK, Emniyet ve Jandarma'ya Sarsılmaz Kampanyaları!",
      'EGM Personeline Özel İndirim',
      'Emniyet Genel Müdürlüğüne Özel Kampanya',
    ]) {
      final insights = CampaignInsights.of(_c({'baslik': title}));
      expect(insights.matches(CampaignAudience.police), isTrue, reason: title);
    }
    final shared = CampaignInsights.of(
      _c({'baslik': "TSK, Emniyet ve Jandarma'ya Sarsılmaz Kampanyaları!"}),
    );
    expect(shared.audiences, {
      CampaignAudience.police,
      CampaignAudience.military,
      CampaignAudience.gendarmerie,
    });
  });

  test('foldTr', () {
    expect(foldTr('ÖĞRETMENLERE  Özel'), 'ogretmenlere ozel');
    expect(foldTr('İBB Çalışanları'), 'ibb calisanlari');
  });

  test('Rotalink katılım duyurusu kurum kampanyası sayılmaz', () {
    final promotion = _c({
      'baslik': 'Tesisiniz veya kampanyanız Rotalink’te yer alsın',
      'aciklama': 'Kamu personeli ve TSK mensuplarına ulaşın.',
      'link': 'mailto:rotalinkinfo@gmail.com?subject=Rotalink',
      'etiketler': ['TSK', 'Kamu Personeli'],
    });
    expect(promotion.isRotalinkPromotion, isTrue);
    final insights = CampaignInsights.of(promotion);
    expect(insights.audiences, isEmpty);
    for (final audience in CampaignAudience.values) {
      expect(insights.matches(audience), isFalse, reason: audience.label);
    }
    expect(
      _c({
        'baslik': 'Tesisiniz veya kampanyanız Rotalink’te yer alsın',
        'link': 'https://example.com/kampanya',
      }).isRotalinkPromotion,
      isFalse,
    );
  });

  test('ücretsiz veya bedava fırsatları doğru tespit eder, olumsuzlukları eler', () {
    final freeTitle = _c({
      'baslik': 'ÜCRETSİZ Boğaz Turu – Üsküdar Belediyesi',
      'etiketler': ['İstanbul', 'Gezi'],
    });
    expect(CampaignInsights.of(freeTitle).isFree, isTrue);

    final freeTag = _c({
      'baslik': '7/24 Kütüphane İkramı',
      'etiketler': ['İstanbul', 'Ücretsiz'],
    });
    expect(CampaignInsights.of(freeTag).isFree, isTrue);

    final paidDiscount = _c({
      'baslik': 'Öğretmenlere %20 İndirim',
      'etiketler': ['Öğretmen'],
    });
    expect(CampaignInsights.of(paidDiscount).isFree, isFalse);

    final negated = _c({
      'baslik': 'Hizmet ücretsiz değil, indirimlidir',
      'etiketler': ['Kamu Personeli'],
    });
    expect(CampaignInsights.of(negated).isFree, isFalse);
  });
}
