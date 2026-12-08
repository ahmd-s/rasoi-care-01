import 'dart:io';
import 'dart:ui' as ui;

import 'package:care_plus_partner/core/widgets/brand_logo.dart';
import 'package:care_plus_partner/features/auth/auth_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _res = 'android/app/src/main/res';
String _read(String path) => File('$_res/$path').readAsStringSync();

void main() {
  group('in-app splash', () {
    testWidgets('is white with only the Rasoi Care logo — no tagline, no badge, no beige', (t) async {
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
        GoRoute(path: '/login', builder: (_, __) => const Scaffold(body: Text('NEXT_SCREEN'))),
      ]);
      await t.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
      await t.pump();

      final scaffold = t.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, Colors.white);
      expect(find.byType(BrandLogo), findsOneWidget);
      expect(find.byType(Text), findsNothing, reason: 'no tagline, badge or any other text');
      final image = t.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName,
          'assets/brand/rasoi_care_primary_logo_transparent.png');
      expect(t.getSize(find.byType(BrandLogo)), const Size(160, 160));

      // The splash then hands over to the first real screen.
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.text('NEXT_SCREEN'), findsOneWidget);
    });
  });

  group('native splash resources', () {
    test('launch background is white in light and dark, never the old beige or pine', () {
      for (final f in ['values/colors.xml', 'values-night/colors.xml']) {
        final xml = _read(f);
        expect(xml, contains('name="launch_background">#FFFFFFFF<'), reason: f);
      }
      for (final f in ['drawable/launch_background.xml', 'drawable-v21/launch_background.xml']) {
        final xml = _read(f);
        expect(xml, contains('@color/launch_background'), reason: f);
        expect(xml, contains('@drawable/splash_logo'), reason: f);
        expect(xml, contains('android:width="160dp"'), reason: f);
      }
      for (final f in [
        'values/colors.xml',
        'values-night/colors.xml',
        'drawable/launch_background.xml',
        'drawable-v21/launch_background.xml',
        'values-v31/styles.xml',
        'values-night-v31/styles.xml',
      ]) {
        expect(_read(f).toLowerCase(), isNot(contains('fbf7ed')), reason: f);
        expect(_read(f).toLowerCase(), isNot(contains('17493c')), reason: f);
      }
    });

    test('Android 12+ splash uses a white background, the logo and no icon backdrop', () {
      for (final f in ['values-v31/styles.xml', 'values-night-v31/styles.xml']) {
        final xml = _read(f);
        expect(xml, contains('windowSplashScreenBackground">@color/launch_background<'), reason: f);
        expect(xml, contains('windowSplashScreenAnimatedIcon">@drawable/splash_icon_v31<'), reason: f);
        expect(xml,
            contains('windowSplashScreenIconBackgroundColor">@android:color/transparent<'),
            reason: f);
      }
    });

    test('the Android 12+ splash icon is a transparent 288dp canvas whose logo fits the circular mask',
        () async {
      final bytes = File('$_res/drawable-xxxhdpi/splash_icon_v31.png').readAsBytesSync();
      final image = await decodeImageFromList(bytes);
      expect([image.width, image.height], [1152, 1152]); // 288dp at xxxhdpi
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int alpha(int x, int y) => data.getUint8((y * 1152 + x) * 4 + 3);

      for (final p in [(0, 0), (1151, 0), (0, 1151), (1151, 1151)]) {
        expect(alpha(p.$1, p.$2), 0, reason: 'corner $p must be transparent (no backdrop block)');
      }
      // Android masks the icon to a 192dp circle (radius 384px at this size);
      // every visible pixel must stay inside it so the wordmark is never cut.
      var maxRadius = 0.0;
      var opaque = 0;
      for (var y = 0; y < 1152; y += 2) {
        for (var x = 0; x < 1152; x += 2) {
          if (alpha(x, y) > 8) {
            opaque++;
            final r = ((x - 576) * (x - 576) + (y - 576) * (y - 576)).toDouble();
            if (r > maxRadius) maxRadius = r;
          }
        }
      }
      expect(opaque, greaterThan(10000), reason: 'the logo is actually drawn');
      expect(maxRadius, lessThanOrEqualTo(384.0 * 384.0));
    });

    test('the bundled logo has a transparent background (corners fully clear)', () async {
      final bytes =
          File('assets/brand/rasoi_care_primary_logo_transparent.png').readAsBytesSync();
      final image = await decodeImageFromList(bytes);
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int alpha(int x, int y) => data.getUint8((y * image.width + x) * 4 + 3);
      for (final p in [(0, 0), (image.width - 1, 0), (0, image.height - 1), (image.width - 1, image.height - 1)]) {
        expect(alpha(p.$1, p.$2), 0, reason: 'corner $p');
      }
    });
  });
}
