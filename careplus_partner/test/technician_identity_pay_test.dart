import 'package:care_plus_partner/core/theme/care_plus_theme.dart';
import 'package:care_plus_partner/data/api/earnings_dto.dart';
import 'package:care_plus_partner/data/models.dart';
import 'package:care_plus_partner/data/repository.dart';
import 'package:care_plus_partner/features/apply/tech_pending_screen.dart';
import 'package:care_plus_partner/features/apply/tech_profile_screen.dart';
import 'package:care_plus_partner/features/earnings/payroll_pay_card.dart';
import 'package:care_plus_partner/features/jobs/tech_jobs_screen.dart';
import 'package:care_plus_partner/features/jobs/technician_identity_card.dart';
import 'package:care_plus_partner/l10n/app_localizations.dart';
import 'package:care_plus_partner/state/auth_providers.dart';
import 'package:care_plus_partner/state/providers.dart';
import 'package:care_plus_partner/state/technician_location_reporter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget _app(Widget home, {List<Override> overrides = const []}) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: CarePlusTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

AppLocalizations _l(WidgetTester t) =>
    AppLocalizations.of(t.element(find.byType(Scaffold).first))!;

Map<String, dynamic> _me({
  String employment = 'payroll',
  Object? salary,
  Object? petrol,
  String? vehicle,
  String reviewStatus = 'verified',
  bool verified = true,
  String? reason,
}) =>
    {
      'name': 'Asha Kale',
      'partnerCode': 'RC-ABC234',
      'verified': verified,
      'applicationSubmitted': true,
      'employmentType': employment,
      'basicSalaryPaise': salary,
      'petrolAllowancePaise': petrol,
      'vehicleRegistration': vehicle,
      'reviewStatus': reviewStatus,
      'rejectionReason': reason,
      'rating': 5.0,
      'jobsCompleted': 0,
    };

class _FakeRepo implements PartnerRepository {
  @override
  TechStats techStats() => const TechStats(
      earningsTodayPaise: 0,
      jobsDone: 0,
      jobsTotal: 0,
      rating: 5,
      jobsCompletedTotal: 0,
      onDuty: true);
  @override
  JobRequest? incomingRequest() => null;
  @override
  List<RouteStop> routeToday() => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopReporter extends TechnicianLocationReporterVM {
  @override
  bool build() => false;
}

void main() {
  group('dashboard identity', () {
    testWidgets('shows the real name and technician ID above the earnings card', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const TechJobsScreen(), overrides: [
        repositoryProvider.overrideWithValue(_FakeRepo()),
        technicianLocationReporterProvider.overrideWith(_NoopReporter.new),
        technicianMeProvider.overrideWith((ref) => _me()),
      ]));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('technician-identity-card')), findsOneWidget);
      expect(find.text('Asha Kale'), findsWidgets);
      expect(find.text('Technician ID: RC-ABC234'), findsOneWidget);
      final identityY = t.getTopLeft(find.byKey(const Key('technician-identity-card'))).dy;
      final earningsY = t.getTopLeft(find.text(_l(t).jobsTodaysEarnings.toUpperCase())).dy;
      expect(identityY, lessThan(earningsY), reason: 'identity must sit above the earnings card');
    });

    testWidgets('a technician with no ID yet is told so — no ID is invented', (t) async {
      await t.pumpWidget(_app(const Scaffold(
          body: TechnicianIdentityCard(name: 'Asha Kale', partnerCode: null))));
      final l = _l(t);
      expect(find.text(l.identityIdPending), findsOneWidget);
      expect(find.textContaining('RC-'), findsNothing);
    });

    testWidgets('a missing name is stated, not replaced with a made-up one', (t) async {
      await t.pumpWidget(_app(const Scaffold(
          body: TechnicianIdentityCard(name: '  ', partnerCode: 'RC-ABC234'))));
      expect(find.text(_l(t).identityNameMissing), findsOneWidget);
    });
  });

  group('payroll pay', () {
    testWidgets('shows the persisted salary and allowance in rupees', (t) async {
      await t.pumpWidget(_app(const Scaffold(
          body: PayrollPayCard(basicSalaryPaise: 2500000, petrolAllowancePaise: 150000))));
      expect(find.text('₹25,000'), findsOneWidget);
      expect(find.text('₹1,500'), findsOneWidget);
    });

    testWidgets('an amount the owner has not set is "Not set yet", never ₹0', (t) async {
      await t.pumpWidget(_app(const Scaffold(
          body: PayrollPayCard(basicSalaryPaise: null, petrolAllowancePaise: null))));
      expect(find.text(_l(t).payrollNotSet), findsNWidgets(2));
      expect(find.text('₹0'), findsNothing);
    });

    testWidgets('an explicit zero allowance is shown as ₹0 because the owner set it', (t) async {
      await t.pumpWidget(_app(const Scaffold(
          body: PayrollPayCard(basicSalaryPaise: 1800000, petrolAllowancePaise: 0))));
      expect(find.text('₹0'), findsOneWidget);
      expect(find.text('₹18,000'), findsOneWidget);
    });

    test('the earnings payload carries the pay for payroll and null otherwise', () {
      final payroll = TechEarningsSummary.fromJson(
          {'employmentType': 'payroll', 'basicSalaryPaise': 2500000, 'petrolAllowancePaise': 0});
      expect(payroll.isPayroll, isTrue);
      expect(payroll.basicSalaryPaise, 2500000);
      expect(payroll.petrolAllowancePaise, 0);
      final outsourced = TechEarningsSummary.fromJson({'employmentType': 'outsourced'});
      expect(outsourced.basicSalaryPaise, isNull);
      expect(outsourced.petrolAllowancePaise, isNull);
    });
  });

  group('profile', () {
    Future<void> pump(WidgetTester t, Map<String, dynamic> me) async {
      t.view.physicalSize = const Size(1080, 2600);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const TechProfileScreen(),
          overrides: [technicianMeProvider.overrideWith((ref) => me)]));
      await t.pump();
    }

    testWidgets('payroll: shows employment type, vehicle and the stored pay', (t) async {
      await pump(t, _me(salary: 2500000, petrol: 150000, vehicle: 'MH31AB1234'));
      final l = _l(t);
      expect(find.text(l.applyEmploymentPayroll), findsOneWidget);
      expect(find.text('MH 31 AB 1234'), findsOneWidget);
      expect(find.byKey(const Key('payroll-pay-card')), findsOneWidget);
      expect(find.text('₹25,000'), findsOneWidget);
      expect(find.text('₹1,500'), findsOneWidget);
    });

    testWidgets('payroll with nothing set yet says so', (t) async {
      await pump(t, _me());
      expect(find.text(_l(t).payrollNotSet), findsNWidgets(2));
    });

    testWidgets('outsourced: no payroll pay card, own label shown', (t) async {
      await pump(t, _me(employment: 'outsourced'));
      expect(find.byKey(const Key('payroll-pay-card')), findsNothing);
      expect(find.text(_l(t).applyEmploymentOutsourced), findsOneWidget);
    });

    testWidgets('no vehicle number is prompted for, never invented', (t) async {
      await pump(t, _me());
      expect(find.text(_l(t).profileVehicleNotAdded), findsOneWidget);
    });

    testWidgets('a rejected application is flagged as needing changes', (t) async {
      await pump(t, _me(verified: false, reviewStatus: 'rejected', reason: 'PAN unreadable'));
      expect(find.text(_l(t).profileRejected), findsOneWidget);
    });
  });

  group('pending / rejected', () {
    Future<void> pump(WidgetTester t, Map<String, dynamic> me) async {
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const TechPendingScreen()),
        GoRoute(
            path: '/tech/apply',
            builder: (_, state) => Scaffold(body: Text('APPLY_FORM ${(state.extra as Map)['name']}'))),
      ]);
      await t.pumpWidget(ProviderScope(
        overrides: [technicianMeProvider.overrideWith((ref) => me)],
        child: MaterialApp.router(
          theme: CarePlusTheme.light(),
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));
      await t.pump();
    }

    testWidgets('a rejection shows the reason and lets the technician edit and resubmit', (t) async {
      await pump(t, _me(verified: false, reviewStatus: 'rejected', reason: 'PAN photo is unreadable'));
      expect(find.byKey(const Key('application-rejected')), findsOneWidget);
      expect(find.text('PAN photo is unreadable'), findsOneWidget);
      await t.tap(find.byKey(const Key('edit-and-resubmit')));
      await t.pumpAndSettle();
      expect(find.text('APPLY_FORM Asha Kale'), findsOneWidget);
    });

    testWidgets('an ordinary pending application keeps the waiting screen', (t) async {
      await pump(t, _me(verified: false, reviewStatus: 'pending'));
      expect(find.byKey(const Key('application-rejected')), findsNothing);
      expect(find.text(_l(t).pendingTitle), findsOneWidget);
    });
  });
}
