import 'package:care_plus/core/theme/care_plus_theme.dart';
import 'package:care_plus/core/widgets/care_widgets.dart';
import 'package:care_plus/data/mock_repository.dart';
import 'package:care_plus/data/models.dart';
import 'package:care_plus/features/catalog/catalog_screens.dart';
import 'package:care_plus/features/home/home_screen.dart';
import 'package:care_plus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget _app(GoRouter router) => ProviderScope(
      child: MaterialApp.router(
        theme: CarePlusTheme.light(),
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );

void _bigScreen(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
}

void main() {
  testWidgets('catalogue search filters by appliance and service name', (t) async {
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.resetPhysicalSize);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const CatalogScreen()),
    ]);
    await t.pumpWidget(_app(router));
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField), 'steam');
    await t.pumpAndSettle();
    expect(find.text(Appliance.chimney.label), findsOneWidget);
    expect(find.text(Appliance.hob.label), findsNothing);

    await t.enterText(find.byType(TextField), 'no-such-appliance');
    await t.pumpAndSettle();
    expect(find.text('No matching services. Try another appliance or service name.'),
        findsOneWidget);
  });

  testWidgets('catalogue "From" price is the category minimum, not an index', (t) async {
    _bigScreen(t);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const CatalogScreen()),
    ]);
    await t.pumpWidget(_app(router));
    await t.pumpAndSettle();
    final repo = MockRepository();
    final chimenyMin = repo
        .servicesFor(Appliance.chimney)
        .map((s) => s.fromPricePaise)
        .reduce((a, b) => a < b ? a : b);
    expect(chimenyMin, 19900); // chimney Repair
    expect(find.text(Money.rupees(chimenyMin)), findsWidgets);
  });

  testWidgets('home green banner reads Customer Kitchen Passport and opens /passport',
      (t) async {
    _bigScreen(t);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
      GoRoute(path: '/passport', builder: (_, __) => const Scaffold(body: Text('PASSPORT_SCREEN'))),
    ]);
    await t.pumpWidget(_app(router));
    await t.pumpAndSettle();
    expect(find.text('Customer Kitchen Passport'), findsOneWidget);
    await t.tap(find.text('Customer Kitchen Passport'));
    await t.pumpAndSettle();
    expect(find.text('PASSPORT_SCREEN'), findsOneWidget);
    router.pop(); // Back must return to Home, not another tab.
    await t.pumpAndSettle();
    expect(find.text('PASSPORT_SCREEN'), findsNothing);
    expect(find.text('Customer Kitchen Passport'), findsOneWidget);
  });

  testWidgets('no service is preselected and only one can be chosen per visit',
      (t) async {
    _bigScreen(t);
    final router = GoRouter(
      initialLocation: '/services/hob',
      routes: [
        GoRoute(
          path: '/services/:appliance',
          builder: (_, s) => ServiceDetailScreen(
              appliance: Appliance.values.byName(s.pathParameters['appliance']!)),
        ),
      ],
    );
    await t.pumpWidget(_app(router));
    await t.pumpAndSettle();
    final dock = find.byType(Dock);
    expect(find.descendant(of: dock, matching: find.text('CHOOSE A SERVICE')), findsOneWidget);
    await t.tap(find.text('Add').first);
    await t.pumpAndSettle();
    expect(find.descendant(of: dock, matching: find.text(Money.rupees(69900))), findsOneWidget);
    await t.tap(find.text('Add').first); // the other service replaces it
    await t.pumpAndSettle();
    expect(find.descendant(of: dock, matching: find.text(Money.rupees(49900))), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
  });
}
