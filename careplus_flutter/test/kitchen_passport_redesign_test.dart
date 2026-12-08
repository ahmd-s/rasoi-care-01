import 'package:care_plus/core/theme/care_plus_theme.dart';
import 'package:care_plus/data/api/passport_client.dart';
import 'package:care_plus/data/firebase/firestore_user_profile_service.dart';
import 'package:care_plus/data/models.dart';
import 'package:care_plus/features/passport/kitchen_passport_screen.dart';
import 'package:care_plus/features/passport/passport_trend.dart';
import 'package:care_plus/l10n/app_localizations.dart';
import 'package:care_plus/state/firestore_providers.dart';
import 'package:care_plus/state/passport_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

PassportVisit _visit(int? score, DateTime? date) => PassportVisit(
    date: date,
    serviceName: 'Service',
    score: score,
    status: null,
    safetyFlagged: false);

PassportAppliance _a({
  String id = 'A1',
  String category = 'hob',
  int? score = 80,
  String? status = 'healthy',
  int? days = 21,
  List<PassportVisit> history = const [],
  List<String> items = const [],
}) =>
    PassportAppliance(
      id: id,
      category: category,
      brand: 'Elica',
      model: '',
      score: score,
      status: status,
      checksTested: 8,
      checksTotal: 8,
      notEnoughChecks: score == null,
      safetyFlagged: false,
      attentionItems: items,
      includesPhotoReview: false,
      nextService: days == null
          ? null
          : PassportNextService(urgency: 'soon', estimatedDays: days),
      history: history,
    );

KitchenPassport _p(List<PassportAppliance> list,
        {int? score = 80, String? status = 'healthy', PassportNextService? next}) =>
    KitchenPassport(
      score: score,
      status: status,
      registeredCount: list.length,
      assessedCount: list.where((a) => a.score != null).length,
      safetyFlagged: false,
      nextService: next ??
          (list.isEmpty
              ? null
              : PassportNextService(
                  urgency: 'soon', estimatedDays: 21, applianceId: list.first.id)),
      appliances: list,
      needsAttention: [
        for (final a in list)
          if (a.attentionItems.isNotEmpty) a.id
      ],
    );

class _Client extends PassportClient {
  _Client(this.passport) : super(tokenProvider: () async => 't');
  final KitchenPassport passport;
  @override
  Future<PassportResult> overview() async => PassportResult.ok(passport);
}

Booking _booking(String id, String title, BookingStatus status) => Booking(
      id: id,
      title: title,
      appliance: Appliance.chimney,
      status: status,
      whenLabel: 'Tomorrow, 10:00',
      addressLabel: 'Home',
      totalPaise: 129900,
    );

Future<GoRouter> _pump(
  WidgetTester t,
  KitchenPassport passport, {
  List<Booking> requests = const [],
  UserProfile? profile,
  Locale locale = const Locale('en'),
}) async {
  t.view.physicalSize = const Size(390, 3200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const KitchenPassportScreen()),
    GoRoute(path: '/services', builder: (_, __) => const Scaffold(body: Text('SERVICES_PAGE'))),
    GoRoute(path: '/bookings', builder: (_, __) => const Scaffold(body: Text('BOOKINGS_PAGE'))),
    GoRoute(path: '/account', builder: (_, __) => const Scaffold(body: Text('ACCOUNT_PAGE'))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      passportClientProvider.overrideWithValue(_Client(passport)),
      passportRequestsProvider.overrideWithValue(requests),
      userProfileStreamProvider.overrideWith((ref) => Stream.value(profile)),
    ],
    child: MaterialApp.router(
      theme: CarePlusTheme.light(),
      locale: locale,
      routerConfig: router,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ),
  ));
  await t.pumpAndSettle();
  return router;
}

Future<void> _tab(WidgetTester t, String tab) async {
  await t.ensureVisible(find.byKey(ValueKey('passport-tab-$tab')));
  await t.tap(find.byKey(ValueKey('passport-tab-$tab')));
  await t.pumpAndSettle();
}

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  group('hero banner', () {
    testWidgets('says Customer Kitchen Passport and names the kitchen from the real profile',
        (t) async {
      await _pump(
          t,
          _p([_a()]),
          profile: const UserProfile(
              name: 'Asha Kale', phone: '', email: '', address: ''));
      expect(find.text('CUSTOMER KITCHEN PASSPORT'), findsOneWidget);
      expect(_text(t, 'passport-hero-title'), "Asha Kale's Kitchen");
      expect(_text(t, 'passport-kitchen-score'), '80');
    });

    testWidgets('without a profile name it says "Your Kitchen", not an invented name', (t) async {
      await _pump(t, _p([_a()]));
      expect(_text(t, 'passport-hero-title'), 'Your Kitchen');
    });

    testWidgets('Request service opens the services tab', (t) async {
      await _pump(t, _p([_a()]));
      await t.tap(find.byKey(const ValueKey('passport-request-service')));
      await t.pumpAndSettle();
      expect(find.text('SERVICES_PAGE'), findsOneWidget);
    });
  });

  group('overview tiles', () {
    testWidgets('show the real score, appliance count, due count and open requests', (t) async {
      await _pump(
          t,
          _p([_a(id: 'A1', days: 10), _a(id: 'A2', category: 'chimney', days: 45)]),
          requests: [_booking('B1', 'Deep clean', BookingStatus.scheduled)]);
      Finder tile(String k, String s) => find.descendant(
          of: find.byKey(ValueKey(k)), matching: find.text(s));
      expect(tile('passport-tile-score', '80/100'), findsOneWidget);
      expect(tile('passport-tile-appliances', '2'), findsOneWidget);
      expect(tile('passport-tile-appliances', '1 due within 30 days'), findsOneWidget);
      expect(tile('passport-tile-next', 'Within about 21 days'), findsOneWidget);
      expect(tile('passport-tile-requests', '1'), findsOneWidget);
    });

    testWidgets('nothing due says so; no recommendation is not invented', (t) async {
      await _pump(
          t,
          KitchenPassport(
              score: 80,
              status: 'healthy',
              registeredCount: 1,
              assessedCount: 1,
              safetyFlagged: false,
              nextService: null,
              appliances: [_a(days: null)],
              needsAttention: const []));
      Finder tile(String k, String s) => find.descendant(
          of: find.byKey(ValueKey(k)), matching: find.text(s));
      expect(tile('passport-tile-appliances', 'None due within 30 days'), findsOneWidget);
      expect(tile('passport-tile-next', 'No recommendation yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('passport-next-service')), findsNothing);
    });

    testWidgets('an appliance health row opens the Appliances tab', (t) async {
      await _pump(t, _p([_a()]));
      await t.tap(find.byKey(const ValueKey('passport-health-A1')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('passport-appliance-A1')), findsOneWidget);
    });

    testWidgets('the status band repeats the real score and status', (t) async {
      await _pump(t, _p([_a()]));
      final band = find.byKey(const ValueKey('passport-status-band'));
      expect(find.descendant(of: band, matching: find.text('80/100')), findsOneWidget);
      expect(find.descendant(of: band, matching: find.text('Healthy')), findsOneWidget);
    });
  });

  group('appliances tab and trend', () {
    testWidgets('trend is taken from the real scored visits', (t) async {
      final d = DateTime.utc(2026, 10, 1);
      await _pump(
          t,
          _p([
            _a(id: 'UP', category: 'hob', history: [
              _visit(90, d.add(const Duration(days: 30))),
              _visit(80, d),
            ]),
            _a(id: 'DOWN', category: 'chimney', history: [
              _visit(70, d.add(const Duration(days: 30))),
              _visit(88, d),
            ]),
            _a(id: 'SAME', category: 'dishwasher', history: [
              _visit(81, d.add(const Duration(days: 30))),
              _visit(80, d),
            ]),
            _a(id: 'ONE', category: 'microwave', history: [_visit(85, d)]),
            _a(id: 'NONE', category: 'refrigerator', history: const []),
          ]));
      await _tab(t, 'appliances');
      String label(String id) => _text(t, 'passport-trend-label-$id');
      expect(label('UP'), 'Improving');
      expect(label('DOWN'), 'Declining');
      expect(label('SAME'), 'Stable');
      expect(label('ONE'), 'Baseline set');
      expect(label('NONE'), 'Not enough checked visits yet');
    });

    test('trend rules: threshold, ordering by date, undated visits never guessed', () {
      final d = DateTime.utc(2026, 10, 1);
      PassportTrend of(List<PassportVisit> h) => passportTrendOf(_a(history: h));
      // Order in the list does not matter — newest by date wins.
      expect(of([_visit(80, d), _visit(90, d.add(const Duration(days: 1)))]),
          PassportTrend.improving);
      expect(of([_visit(80, d), _visit(83, d.add(const Duration(days: 1)))]),
          PassportTrend.improving);
      expect(of([_visit(80, d), _visit(82, d.add(const Duration(days: 1)))]),
          PassportTrend.stable);
      expect(of([_visit(80, d), _visit(77, d.add(const Duration(days: 1)))]),
          PassportTrend.declining);
      // Two scored visits but no dates: no direction is claimed.
      expect(of([_visit(80, null), _visit(95, null)]), PassportTrend.baseline);
      expect(of([_visit(null, d)]), PassportTrend.none);
      expect(of(const []), PassportTrend.none);
    });

    test('due-soon count uses the server estimates only', () {
      final p = _p([_a(id: 'A', days: 30), _a(id: 'B', days: 31), _a(id: 'C', days: null)]);
      expect(appliancesDueWithin(p), 1);
    });
  });

  group('requests tab', () {
    testWidgets('lists the customer\'s real open bookings with a count', (t) async {
      await _pump(t, _p([_a()]), requests: [
        _booking('B1', 'Deep clean', BookingStatus.scheduled),
        _booking('B2', 'Repair visit', BookingStatus.onTheWay),
      ]);
      expect(find.text('Requests · 2'), findsOneWidget);
      await _tab(t, 'requests');
      expect(find.text('Deep clean'), findsOneWidget);
      expect(find.text('Repair visit'), findsOneWidget);
      expect(find.text('On the way'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('passport-view-bookings')));
      await t.pumpAndSettle();
      expect(find.text('BOOKINGS_PAGE'), findsOneWidget);
    });

    testWidgets('with none it says so and offers a new request', (t) async {
      await _pump(t, _p([_a()]));
      await _tab(t, 'requests');
      expect(find.text('No service requests'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('passport-new-request')));
      await t.pumpAndSettle();
      expect(find.text('SERVICES_PAGE'), findsOneWidget);
    });
  });

  group('localization', () {
    for (final entry in {
      'hi': ('ग्राहक किचन पासपोर्ट', 'आपका किचन', 'अनुरोध'),
      'mr': ('ग्राहक किचन पासपोर्ट', 'तुमचे किचन', 'विनंत्या'),
    }.entries) {
      testWidgets('${entry.key}: hero, name fallback and tabs are translated', (t) async {
        await _pump(t, _p([_a()]), locale: Locale(entry.key));
        expect(find.text(entry.value.$1.toUpperCase()), findsOneWidget);
        expect(_text(t, 'passport-hero-title'), entry.value.$2);
        expect(find.text(entry.value.$3), findsOneWidget);
      });
    }

    testWidgets('hi: hero title with a name uses the localized pattern', (t) async {
      await _pump(
          t,
          _p([_a()]),
          profile: const UserProfile(name: 'आशा', phone: '', email: '', address: ''),
          locale: const Locale('hi'));
      expect(_text(t, 'passport-hero-title'), 'आशा का किचन');
    });
  });

  testWidgets('every tab fits a 320px screen at 150% text', (t) async {
    t.view.physicalSize = const Size(320, 2400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        passportClientProvider.overrideWithValue(_Client(_p([
          _a(id: 'A1', items: const ['Ignition'], days: 3),
          _a(id: 'A2', category: 'chimney', score: null, status: null, days: null),
        ]))),
        passportRequestsProvider.overrideWithValue(
            [_booking('B1', 'A rather long service name for a chimney deep clean', BookingStatus.inProgress)]),
        userProfileStreamProvider.overrideWith((ref) => Stream.value(null)),
      ],
      child: MaterialApp(
        theme: CarePlusTheme.light(),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!),
        home: const KitchenPassportScreen(),
      ),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (final tab in ['appliances', 'requests', 'overview']) {
      await _tab(t, tab);
      expect(t.takeException(), isNull, reason: tab);
    }
  });
}
