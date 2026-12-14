import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rotalink_flutter/data/firebase_rota_repository.dart';
import 'package:rotalink_flutter/models/misafirhane.dart';
import 'package:rotalink_flutter/screens/home_dashboard_screen.dart';
import 'package:rotalink_flutter/theme/app_theme.dart';

class _Repository extends FirebaseRotaRepository {
  static const _facility = Misafirhane(
    isim: 'Ankara Öğretmenevi',
    il: 'Ankara',
    adres: 'Merkez',
    telefon: '0312 000 00 00',
    latitude: 39.93,
    longitude: 32.85,
    tip: 'Öğretmenevi',
  );

  @override
  RotaDataState get currentState => RotaDataState(
    initialLoadCompleted: true,
    misafirhaneler: List.filled(1450, _facility),
    aramaIcinTumTesisler: List.filled(1450, _facility),
  );

  @override
  Stream<RotaDataState> watchRoot() => Stream.value(currentState);
}

void main() {
  testWidgets(
    'Konaklama ana kartı ve 5 kategori chip şeridi çevrimdışı görsel, dinamik sayı ve tıklamalarla çalışır',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final selected = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: HomeDashboardScreen(
            repository: _Repository(),
            onOpenMap: () {},
            onOpenSearch: () {},
            onSubmitQuery: (_) {},
            onOpenCategory: selected.add,
            onOpenFavorites: () {},
            onOpenRoutePlan: () {},
            onOpenDiscover: () {},
            onOpenNamedRoute: (_) {},
            onOpenKami: () {},
          ),
        ),
      );
      await tester.pump();

      final heroAndChips = tester.widget(
        find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_KonaklamaHeroAndChips',
        ),
      );

      Future<void> show({
        required bool dark,
        required double width,
        double scale = 1,
      }) async {
        tester.view.physicalSize = Size(width, 740);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? buildRotalinkDarkTheme() : buildRotalinkTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: heroAndChips,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(dark: false, width: 390);
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, hasLength(1));
      expect(images.every((im) => im.image is ResizeImage), isTrue);
      expect(find.text('1450 KAMU MİSAFİRHANESİ'), findsOneWidget);
      expect(find.text('Konaklama'), findsOneWidget);

      const names = [
        'Konaklama',
        'Gezi',
        'Yemek',
        'Sosyal',
        'Hediyelik',
        'Kamp',
      ];
      for (final name in names) {
        final target = find.text(name);
        await tester.ensureVisible(target);
        await tester.tap(target);
      }
      await tester.pumpAndSettle();
      expect(selected, [0, 1, 2, 3, 4, 5]);
      expect(tester.takeException(), isNull);

      await show(dark: true, width: 320, scale: 1.6);
      expect(tester.takeException(), isNull);
    },
  );
}
