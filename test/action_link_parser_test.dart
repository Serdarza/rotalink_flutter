import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rotalink_flutter/data/firebase_rota_repository.dart';
import 'package:rotalink_flutter/data/guide_engagement_store.dart';
import 'package:rotalink_flutter/models/campaign.dart';
import 'package:rotalink_flutter/models/guide_item.dart';
import 'package:rotalink_flutter/screens/campaign_detail_screen.dart';
import 'package:rotalink_flutter/screens/guide_detail_screen.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';
import 'package:rotalink_flutter/utils/action_link_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRotaRepo extends FirebaseRotaRepository {
  @override
  RotaDataState? get currentState => null;

  @override
  Stream<RotaDataState> watchRoot() => const Stream.empty();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GuideEngagementStore.instance.resetForTest();
  });

  group('ActionLinkParser', () {
    test('https URL, duz telefon, tel:, kisa hat ve mailto ayrıştırır, guvensizi reddeder', () {
      final web = ActionLinkParser.parse('https://ebilet.tcddtasimacilik.gov.tr');
      expect(web?.kind, ActionLinkKind.web);
      expect(web?.uri.toString(), 'https://ebilet.tcddtasimacilik.gov.tr');

      final landline = ActionLinkParser.parse('0312 123 45 67');
      expect(landline?.kind, ActionLinkKind.phone);
      expect(landline?.uri.toString(), 'tel:03121234567');
      expect(landline?.displayLabel, '0312 123 45 67');

      final callCenter = ActionLinkParser.parse('444 0 123');
      expect(callCenter?.kind, ActionLinkKind.phone);
      expect(callCenter?.uri.toString(), 'tel:4440123');

      final shortCode = ActionLinkParser.parse('153');
      expect(shortCode?.kind, ActionLinkKind.phone);
      expect(shortCode?.uri.toString(), 'tel:153');

      final intl = ActionLinkParser.parse('+90 (532) 111 22 33');
      expect(intl?.kind, ActionLinkKind.phone);
      expect(intl?.uri.toString(), 'tel:+905321112233');

      final telPrefixed = ActionLinkParser.parse('tel:0212 444 0 000');
      expect(telPrefixed?.kind, ActionLinkKind.phone);
      expect(telPrefixed?.uri.toString(), 'tel:02124440000');
      expect(ActionLinkParser.sanitize('tel:0212 444 0 000'), '0212 444 0 000');

      final mail = ActionLinkParser.parse('mailto:info@rotalink.tr');
      expect(mail?.kind, ActionLinkKind.email);
      expect(mail?.uri.toString(), 'mailto:info@rotalink.tr');

      expect(ActionLinkParser.parse('javascript:alert(1)'), isNull);
      expect(ActionLinkParser.parse('12'), isNull);
      expect(ActionLinkParser.parse('bilgi@hatali'), isNull);
      expect(ActionLinkParser.sanitize('javascript:alert(1)'), isEmpty);
    });

    test('GuideItem.tryParse duz telefon numarasini resmiLink olarak korur', () {
      final parsed = GuideItem.tryParse({
        'id': 'belediye-danisma',
        'kategori': 'belediye',
        'baslik': 'Ücretsiz Ring Hattı',
        'resmiLink': '444 0 153',
      });
      expect(parsed, isNotNull);
      expect(parsed!.resmiLink, '444 0 153');
    });
  });

  group('Widget Tests', () {
    testWidgets('GuideDetailScreen telefon resmiLink icin yesil Hemen Ara butonu gosterir', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      const guide = GuideItem(
        id: 'tel-test',
        kategori: GuideCategory.belediye,
        baslik: 'Belediye Bilgi Hattı',
        altBaslik: '7/24 telefonla bilgi',
        ucretsizMi: true,
        resmiLink: '0312 123 45 67',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('tr', 'TR')],
          home: GuideDetailScreen(
            guide: guide,
            repository: _FakeRotaRepo(),
            onOpenProvince: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hemen Ara (0312 123 45 67)'), findsOneWidget);
      expect(find.byIcon(Icons.call_rounded), findsOneWidget);
      expect(find.text('Resmi Kaynağı Aç'), findsNothing);
    });

    testWidgets('CampaignDetailScreen telefon linkUrl icin Hemen Ara butonu gosterir ve 3. taraf uyarisini gizler', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      const campaign = Campaign(
        id: 'camp-tel',
        title: 'Özel İndirim Hattı',
        organization: 'Kurum A',
        summary: 'Telefonla başvuru yapabilirsiniz.',
        linkUrl: '444 0 123',
        createdAt: null,
        tags: [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildRotalinkTheme(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('tr', 'TR')],
          home: const CampaignDetailScreen(campaign: campaign),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hemen Ara (444 0 123)'), findsOneWidget);
      expect(find.byIcon(Icons.call_rounded), findsOneWidget);
      expect(
        find.textContaining('üçüncü taraf bir kaynağa'),
        findsNothing,
      );
    });
  });
}
