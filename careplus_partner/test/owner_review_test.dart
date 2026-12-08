import 'package:care_plus_partner/core/theme/care_plus_theme.dart';
import 'package:care_plus_partner/data/operations/api_repository.dart';
import 'package:care_plus_partner/data/operations/models.dart';
import 'package:care_plus_partner/features/operations/team_screen.dart';
import 'package:care_plus_partner/state/auth_providers.dart';
import 'package:care_plus_partner/state/operations_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeOps extends ChangeNotifier implements OperationsApiRepository {
  _FakeOps(this.members);
  List<AdminTeamMember> members;
  final verifyCalls = <({String id, int? salary, int? petrol})>[];
  final rejectCalls = <({String id, String reason})>[];
  final payCalls = <({String id, int salary, int petrol})>[];
  ReviewOutcome payResult = const ReviewOutcome.ok();
  ReviewOutcome verifyResult = const ReviewOutcome.ok();
  ReviewOutcome rejectResult = const ReviewOutcome.ok();

  @override
  List<AdminTeamMember>? team() => members;
  @override
  bool fetchFailed(String name) => false;
  @override
  Future<TechnicianEarnings?> fetchTechnicianEarnings(String id) async => null;
  @override
  Future<Map<String, String>> documentHeaders() async => {'Authorization': 'Bearer test'};
  @override
  String documentUrl(String id, String kind) => 'https://example.invalid/$id/$kind';

  @override
  Future<ReviewOutcome> verifyTechnician(String technicianId,
      {int? basicSalaryPaise, int? petrolAllowancePaise}) async {
    verifyCalls.add((id: technicianId, salary: basicSalaryPaise, petrol: petrolAllowancePaise));
    return verifyResult;
  }

  @override
  Future<ReviewOutcome> setTechnicianCompensation(String technicianId,
      {required int basicSalaryPaise, required int petrolAllowancePaise}) async {
    payCalls.add((id: technicianId, salary: basicSalaryPaise, petrol: petrolAllowancePaise));
    return payResult;
  }

  @override
  Future<ReviewOutcome> rejectTechnician(String technicianId, String reason) async {
    rejectCalls.add((id: technicianId, reason: reason));
    return rejectResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

AdminTeamMember _member({
  String employment = 'payroll',
  List<String> missing = const [],
  bool deferred = false,
  bool compensationSupported = true,
  bool verified = false,
  String? vehicle,
  int? salary,
  int? petrol,
  String? reviewStatus,
  String? rejectionReason,
}) =>
    AdminTeamMember(
      id: 'TECH-1',
      name: 'Asha Kale',
      initials: 'AK',
      specialties: 'RasoiAir',
      statsLabel: '0 jobs',
      rating: 5,
      duty: DutyStatus.offDuty,
      area: 'Nagpur',
      verified: verified,
      applicationSubmitted: true,
      employmentType: employment,
      aadharDocumentReady: !missing.contains('Aadhaar front image'),
      aadharDocumentBackReady: !missing.contains('Aadhaar back image'),
      panDocumentReady: !missing.contains('PAN image'),
      missingDocuments: missing,
      documentsDeferred: deferred,
      compensationSupported: compensationSupported,
      vehicleRegistration: vehicle,
      basicSalaryPaise: salary,
      petrolAllowancePaise: petrol,
      reviewStatus: reviewStatus ?? (verified ? 'verified' : 'pending'),
      rejectionReason: rejectionReason,
      partnerCode: verified ? 'RC-ABC234' : null,
    );

Future<_FakeOps> _open(
  WidgetTester t,
  AdminTeamMember member, {
  AdminRole role = AdminRole.owner,
}) async {
  t.view.physicalSize = const Size(1080, 4200);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final ops = _FakeOps([member]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      operationsRepositoryProvider.overrideWith((ref) => ops),
      currentRoleProvider.overrideWithValue(role),
    ],
    child: MaterialApp(theme: CarePlusTheme.light(), home: const TeamScreen()),
  ));
  await t.pump();
  await t.tap(find.text('Asha Kale'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  return ops;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  group('whole-rupee entry', () {
    test('converts to paise and rejects anything that is not a plain number', () {
      expect(rupeesToPaise('25000'), 2500000);
      expect(rupeesToPaise(' 1,500 '), 150000);
      expect(rupeesToPaise('0'), 0);
      for (final bad in ['', 'abc', '12.5', '-5', '1e5', '₹100', '1234567890']) {
        expect(rupeesToPaise(bad), isNull, reason: bad);
      }
    });
  });

  group('payroll acceptance', () {
    testWidgets('both amounts are required and nothing is sent until they are valid', (t) async {
      final ops = await _open(t, _member());
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      expect(find.text('Enter the basic salary.'), findsOneWidget);
      expect(find.text('Enter the petrol allowance (enter 0 for none).'), findsOneWidget);
      expect(find.byKey(const Key('accept-dialog')), findsNothing);
      expect(ops.verifyCalls, isEmpty);
    });

    testWidgets('zero salary, decimals and junk are refused', (t) async {
      final ops = await _open(t, _member());
      await t.enterText(find.byKey(const Key('basic-salary-field')), '0');
      await t.enterText(find.byKey(const Key('petrol-allowance-field')), '12.5');
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      expect(find.text('Basic salary must be more than ₹0.'), findsOneWidget);
      expect(find.text('Use whole rupees only, e.g. 1500.'), findsOneWidget);
      expect(ops.verifyCalls, isEmpty);
    });

    testWidgets('valid amounts are confirmed and sent to the server in paise', (t) async {
      final ops = await _open(t, _member());
      await t.enterText(find.byKey(const Key('basic-salary-field')), '25000');
      await t.enterText(find.byKey(const Key('petrol-allowance-field')), '1500');
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      expect(find.byKey(const Key('accept-dialog')), findsOneWidget);
      expect(find.textContaining('₹25,000'), findsOneWidget);
      expect(find.textContaining('₹1,500'), findsOneWidget);
      await t.tap(find.byKey(const Key('accept-confirm')));
      await _settle(t);
      expect(ops.verifyCalls, hasLength(1));
      expect(ops.verifyCalls.single.salary, 2500000);
      expect(ops.verifyCalls.single.petrol, 150000);
    });

    testWidgets('an explicit zero petrol allowance is allowed', (t) async {
      final ops = await _open(t, _member());
      await t.enterText(find.byKey(const Key('basic-salary-field')), '18000');
      await t.enterText(find.byKey(const Key('petrol-allowance-field')), '0');
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      await t.tap(find.byKey(const Key('accept-confirm')));
      await _settle(t);
      expect(ops.verifyCalls.single.petrol, 0);
    });

    testWidgets("the server's refusal is shown to the owner", (t) async {
      final ops = await _open(t, _member());
      ops.verifyResult = const ReviewOutcome.failed('Only the owner can accept a payroll technician');
      await t.enterText(find.byKey(const Key('basic-salary-field')), '25000');
      await t.enterText(find.byKey(const Key('petrol-allowance-field')), '1500');
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      await t.tap(find.byKey(const Key('accept-confirm')));
      await _settle(t);
      expect(find.text('Only the owner can accept a payroll technician'), findsOneWidget);
    });

    testWidgets('staff cannot accept a payroll technician', (t) async {
      final ops = await _open(t, _member(), role: AdminRole.staff);
      expect(find.byKey(const Key('basic-salary-field')), findsNothing);
      expect(find.textContaining('Only the owner can accept a payroll technician'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      expect(t.widget<FilledButton>(find.byKey(const Key('accept-button'))).onPressed, isNull);
      expect(ops.verifyCalls, isEmpty);
    });

    testWidgets('a server that predates payroll pay refuses rather than accepting unpaid', (t) async {
      await _open(t, _member(compensationSupported: false));
      expect(find.textContaining("doesn't support payroll pay yet"), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('accept-button'))).onPressed, isNull);
    });
  });

  group('outsourced acceptance', () {
    testWidgets('has no pay fields and sends no amounts', (t) async {
      final ops = await _open(t, _member(employment: 'outsourced'));
      expect(find.byKey(const Key('basic-salary-field')), findsNothing);
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      await t.tap(find.byKey(const Key('accept-button')));
      await _settle(t);
      await t.tap(find.byKey(const Key('accept-confirm')));
      await _settle(t);
      expect(ops.verifyCalls.single.salary, isNull);
      expect(ops.verifyCalls.single.petrol, isNull);
    });
  });

  group('documents', () {
    testWidgets('missing documents are listed and block acceptance', (t) async {
      final ops = await _open(
          t, _member(employment: 'outsourced', missing: ['Aadhaar back image', 'PAN image']));
      expect(find.textContaining('Missing required documents: Aadhaar back image, PAN image'),
          findsOneWidget);
      expect(find.byKey(const Key('doc-missing-Back')), findsOneWidget);
      expect(find.byKey(const Key('doc-missing-PAN')), findsOneWidget);
      expect(find.byKey(const Key('doc-open-aadhar-front')), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      expect(t.widget<FilledButton>(find.byKey(const Key('accept-button'))).onPressed, isNull);
      expect(ops.verifyCalls, isEmpty);
    });

    testWidgets('in staging mode missing documents are noted but do not block', (t) async {
      await _open(t,
          _member(employment: 'outsourced', missing: ['PAN image'], deferred: true));
      expect(find.byKey(const Key('docs-optional-note')), findsOneWidget);
      expect(find.byKey(const Key('accept-blockers')), findsNothing);
      await t.ensureVisible(find.byKey(const Key('accept-button')));
      expect(t.widget<FilledButton>(find.byKey(const Key('accept-button'))).onPressed, isNotNull);
    });

    testWidgets('a submitted document can be opened full screen for inspection', (t) async {
      await _open(t, _member(employment: 'outsourced'));
      await t.ensureVisible(find.byKey(const Key('doc-open-pan')));
      await t.tap(find.byKey(const Key('doc-open-pan')));
      await _settle(t);
      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });

  group('rejection', () {
    testWidgets('needs a reason of at least three characters', (t) async {
      final ops = await _open(t, _member());
      await t.ensureVisible(find.byKey(const Key('reject-button')));
      await t.tap(find.byKey(const Key('reject-button')));
      await _settle(t);
      await t.enterText(find.byKey(const Key('reject-reason-field')), 'no');
      await t.tap(find.byKey(const Key('reject-confirm')));
      await _settle(t);
      expect(find.text('Give a short reason (at least 3 characters).'), findsOneWidget);
      expect(ops.rejectCalls, isEmpty);
    });

    testWidgets('sends the trimmed reason to the server', (t) async {
      final ops = await _open(t, _member());
      await t.ensureVisible(find.byKey(const Key('reject-button')));
      await t.tap(find.byKey(const Key('reject-button')));
      await _settle(t);
      await t.enterText(find.byKey(const Key('reject-reason-field')), '  PAN photo is unreadable ');
      await t.tap(find.byKey(const Key('reject-confirm')));
      await _settle(t);
      expect(ops.rejectCalls.single.id, 'TECH-1');
      expect(ops.rejectCalls.single.reason, 'PAN photo is unreadable');
    });

    testWidgets('a rejected application shows its reason', (t) async {
      await _open(t,
          _member(reviewStatus: 'rejected', rejectionReason: 'PAN photo is unreadable'));
      expect(find.text('Rejected'), findsWidgets);
      expect(find.text('PAN photo is unreadable'), findsOneWidget);
    });
  });

  group('compliance details', () {
    testWidgets('the owner sees the vehicle number, or that none was provided', (t) async {
      await _open(t, _member(vehicle: 'MH31AB1234'));
      expect(find.text('MH 31 AB 1234'), findsOneWidget);
    });

    testWidgets('no vehicle number is shown as not provided, never invented', (t) async {
      await _open(t, _member());
      expect(find.text('Not provided'), findsOneWidget);
    });

    testWidgets('an accepted payroll technician shows the stored pay', (t) async {
      await _open(t, _member(verified: true, salary: 2500000, petrol: 150000));
      expect(find.text('₹25,000'), findsOneWidget);
      expect(find.text('₹1,500'), findsOneWidget);
      expect(find.byKey(const Key('accept-button')), findsNothing);
    });

    testWidgets('an accepted technician whose pay was never recorded says Not set', (t) async {
      await _open(t, _member(verified: true));
      expect(find.text('Not set'), findsNWidgets(2));
    });
  });

  group('pay for an already accepted payroll technician', () {
    testWidgets('pay that was never recorded offers Set pay, and saves it in paise', (t) async {
      final ops = await _open(t, _member(verified: true));
      expect(find.text('Not set'), findsNWidgets(2));
      await t.ensureVisible(find.byKey(const Key('edit-pay-button')));
      expect(find.text('Set pay'), findsOneWidget);
      await t.tap(find.byKey(const Key('edit-pay-button')));
      await _settle(t);
      await t.enterText(find.byKey(const Key('basic-salary-field')), '22000');
      await t.enterText(find.byKey(const Key('petrol-allowance-field')), '1200');
      await t.ensureVisible(find.byKey(const Key('save-pay-button')));
      await t.tap(find.byKey(const Key('save-pay-button')));
      await _settle(t);
      expect(ops.payCalls.single.id, 'TECH-1');
      expect(ops.payCalls.single.salary, 2200000);
      expect(ops.payCalls.single.petrol, 120000);
    });

    testWidgets('stored pay is prefilled in rupees for correction', (t) async {
      await _open(t, _member(verified: true, salary: 2500000, petrol: 150000));
      await t.ensureVisible(find.byKey(const Key('edit-pay-button')));
      expect(find.text('Edit pay'), findsOneWidget);
      await t.tap(find.byKey(const Key('edit-pay-button')));
      await _settle(t);
      expect(find.widgetWithText(TextField, '25000'), findsOneWidget);
      expect(find.widgetWithText(TextField, '1500'), findsOneWidget);
    });

    testWidgets('invalid amounts are refused before anything is sent', (t) async {
      final ops = await _open(t, _member(verified: true, salary: 2500000, petrol: 150000));
      await t.ensureVisible(find.byKey(const Key('edit-pay-button')));
      await t.tap(find.byKey(const Key('edit-pay-button')));
      await _settle(t);
      await t.enterText(find.byKey(const Key('basic-salary-field')), '0');
      await t.ensureVisible(find.byKey(const Key('save-pay-button')));
      await t.tap(find.byKey(const Key('save-pay-button')));
      await _settle(t);
      expect(find.text('Basic salary must be more than ₹0.'), findsOneWidget);
      expect(ops.payCalls, isEmpty);
    });

    testWidgets("the server's refusal is shown", (t) async {
      final ops = await _open(t, _member(verified: true, salary: 2500000, petrol: 150000));
      ops.payResult = const ReviewOutcome.failed('Only the owner can set pay');
      await t.ensureVisible(find.byKey(const Key('edit-pay-button')));
      await t.tap(find.byKey(const Key('edit-pay-button')));
      await _settle(t);
      await t.ensureVisible(find.byKey(const Key('save-pay-button')));
      await t.tap(find.byKey(const Key('save-pay-button')));
      await _settle(t);
      expect(find.text('Only the owner can set pay'), findsOneWidget);
    });

    testWidgets('cancel leaves the stored pay untouched', (t) async {
      final ops = await _open(t, _member(verified: true, salary: 2500000, petrol: 150000));
      await t.ensureVisible(find.byKey(const Key('edit-pay-button')));
      await t.tap(find.byKey(const Key('edit-pay-button')));
      await _settle(t);
      await t.ensureVisible(find.byKey(const Key('cancel-pay-button')));
      await t.tap(find.byKey(const Key('cancel-pay-button')));
      await _settle(t);
      expect(find.byKey(const Key('edit-pay-button')), findsOneWidget);
      expect(ops.payCalls, isEmpty);
    });

    testWidgets('no edit control on an old server, for staff, or for outsourced', (t) async {
      await _open(t, _member(verified: true, compensationSupported: false));
      expect(find.byKey(const Key('edit-pay-button')), findsNothing);
    });

    testWidgets('staff never see pay or the edit control', (t) async {
      await _open(t, _member(verified: true, salary: 2500000, petrol: 150000), role: AdminRole.staff);
      expect(find.byKey(const Key('edit-pay-button')), findsNothing);
      expect(find.text('₹25,000'), findsNothing);
    });

    testWidgets('an outsourced technician has no pay section', (t) async {
      await _open(t, _member(verified: true, employment: 'outsourced'));
      expect(find.text('Payroll pay'.toUpperCase()), findsNothing);
      expect(find.byKey(const Key('edit-pay-button')), findsNothing);
    });
  });
}
