import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rotalink_flutter/data/campaign_repository.dart';
import 'package:rotalink_flutter/screens/discover_screen.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'kampanya karti Ucretsiz rozeti, kurum adi, eklenme tarihi, paylas butonu ve koyu temayi gosterir',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
      final repository = CampaignRepository.instance;
      late Directory directory;

      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp(
          'rotalink_campaign_card_ui_',
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          paths,
          (_) async => directory.path,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          network,
          (_) async => ['none'],
        );
        await File('${directory.path}/rotalink_kampanyalar.json').writeAsString(
          jsonEncode({
            'kampanyalar': [
              {
                'id': 'free-bogaz',
                'baslik': 'ÜCRETSİZ Boğaz Turu',
                'kurum': 'Üsküdar Belediyesi',
                'aciklama': '',
                'tarih': '2026-12-01T00:00:00Z',
                'etiketler': ['İstanbul', 'Ücretsiz', 'Belediye Personeli'],
              },
            ],
          }),
        );
        await repository.ensureLocalDataReady();
      });

      addTearDown(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          paths,
          null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          network,
          null,
        );
        await directory.delete(recursive: true);
      });

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildRotalinkTheme(),
            darkTheme: buildRotalinkDarkTheme(),
            themeMode: mode,
            home: DiscoverScreen(repository: repository),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ÜCRETSİZ Boğaz Turu'), findsOneWidget);
        expect(find.text('Belediye · Üsküdar Belediyesi'), findsOneWidget);
        // Rozette "Ücretsiz" görünür, alt etiketlerde mükerrer "Ücretsiz" çıkmaz.
        expect(find.text('Ücretsiz'), findsOneWidget);
        expect(find.text('İstanbul'), findsOneWidget);
        expect(find.text('01.12.2026'), findsOneWidget);
        expect(find.byTooltip('Paylaş'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
