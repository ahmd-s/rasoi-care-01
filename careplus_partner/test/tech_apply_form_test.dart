import 'dart:io';
import 'dart:math' as math;

import 'package:care_plus_partner/core/theme/care_plus_theme.dart';
import 'package:care_plus_partner/core/widgets/selection_widgets.dart';
import 'package:care_plus_partner/data/firebase/technician_upload_service.dart';
import 'package:care_plus_partner/features/apply/document_image_picker.dart';
import 'package:care_plus_partner/features/apply/tech_apply_screen.dart';
import 'package:care_plus_partner/features/apply/vehicle_registration.dart';
import 'package:care_plus_partner/l10n/app_localizations.dart';
import 'package:care_plus_partner/state/auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scripted upload service: succeeds with a fake URL unless the kind is in
/// [failKinds]; records what it was asked to upload.
class _FakeUploads extends TechnicianUploadService {
  _FakeUploads({this.failKinds = const {}}) : super(firebaseReady: () => true);
  final Set<String> failKinds;
  final attempted = <String>[];

  @override
  Future<UploadResult> uploadResult(File file, {required String kind}) async {
    attempted.add(kind);
    if (failKinds.contains(kind)) {
      return UploadResult.failed(UploadFailure(
          operation: kind, code: 'object-not-found', kind: UploadErrorKind.storageMissing));
    }
    return UploadResult.ok('https://storage.example/$kind.jpg');
  }
}

double _luminance(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The form is normally pushed over the profile screen; when editing it pops
/// back and any snack bar shows on that screen. Reproduce that stack.
class _Host extends StatefulWidget {
  const _Host({this.existing});
  final Map<String, dynamic>? existing;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TechApplyScreen(existing: widget.existing)));
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('PROFILE'));
}

late Directory _tmp;
File _img(String name) => File('${_tmp.path}/$name')..writeAsBytesSync([1, 2, 3]);

Map<String, dynamic> _existing({bool deferred = false, bool submitted = true}) => {
      'name': 'Asha Kale',
      'categories': ['RasoiAir'],
      'category': 'RasoiAir',
      'area': 'Nagpur',
      'experienceYears': 2,
      'dateOfBirth': '1995-05-05',
      'address': '12 Test Road, Nagpur',
      'employmentType': 'payroll',
      'applicationSubmitted': submitted,
      'documentsDeferred': deferred,
      'verified': false,
    };

Future<AppLocalizations> _pump(
  WidgetTester t, {
  Map<String, dynamic>? existing,
  required bool deferred,
  _FakeUploads? uploads,
  List<File?> picks = const [],
  List<Map<String, dynamic>>? sent,
  Map<String, dynamic> Function(Map<String, dynamic> fields)? respond,
  ThemeData? theme,
}) async {
  t.view.physicalSize = const Size(1080, 9000);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final queue = List<File?>.of(picks);
  final record = {...?existing, 'documentsDeferred': deferred};
  await t.pumpWidget(ProviderScope(
    overrides: [
      isProductionApiProvider.overrideWithValue(!deferred),
      technicianMeLoaderProvider.overrideWithValue(() async => record),
      technicianMeProvider.overrideWith((ref) => record),
      technicianUploadServiceProvider.overrideWithValue(uploads ?? _FakeUploads()),
      documentImagePickerProvider
          .overrideWithValue((_) async => queue.isEmpty ? null : queue.removeAt(0)),
      technicianApplicationSubmitterProvider.overrideWithValue((fields) async {
        sent?.add(fields);
        return respond != null ? respond(fields) : {...record, 'vehicleRegistration': fields['vehicleRegistration']};
      }),
    ],
    child: MaterialApp(
      theme: theme ?? CarePlusTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: _Host(existing: existing),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 600)); // route transition
  await t.pump();
  return AppLocalizations.of(t.element(find.byType(TechApplyScreen)))!;
}

/// Advances a little time without waiting for "all animations done": the
/// Aadhaar-back photo starts an OCR spinner and snack bars auto-dismiss after
/// ~4s, either of which would make pumpAndSettle hang or miss the message.
Future<void> _settleBriefly(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _tapDoc(WidgetTester t, String key) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.tap(find.byKey(Key(key)));
  await _settleBriefly(t);
}

Future<void> _save(WidgetTester t, AppLocalizations l) async {
  await t.tap(find.text(l.applySaveChanges));
  await _settleBriefly(t);
}

void main() {
  setUp(() => _tmp = Directory.systemTemp.createTempSync('apply_form'));
  tearDown(() => _tmp.deleteSync(recursive: true));

  group('employment choice', () {
    testWidgets('shows both options with no commission description', (t) async {
      final l = await _pump(t, deferred: false);
      expect(find.byKey(const Key('employment-payroll')), findsOneWidget);
      expect(find.byKey(const Key('employment-outsourced')), findsOneWidget);
      expect(find.text(l.applyEmploymentPayroll), findsOneWidget);
      expect(find.text(l.applyEmploymentOutsourced), findsOneWidget);
      expect(find.textContaining('commission'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('both options are the same size and selection is exclusive', (t) async {
      await _pump(t, deferred: false);
      final a = t.getSize(find.byKey(const Key('employment-payroll')));
      final b = t.getSize(find.byKey(const Key('employment-outsourced')));
      expect(a, b);
      await t.tap(find.byKey(const Key('employment-payroll')));
      await t.pump();
      expect(t.getSemantics(find.byKey(const Key('employment-payroll'))).flagsCollection.isChecked,
          isNot(equals(t.getSemantics(find.byKey(const Key('employment-outsourced'))).flagsCollection.isChecked)));
    });
  });

  group('trade chips', () {
    for (final dark in [false, true]) {
      testWidgets('selected and unselected labels have strong contrast (${dark ? 'dark' : 'light'})',
          (t) async {
        late BuildContext ctx;
        await t.pumpWidget(MaterialApp(
          theme: dark ? CarePlusTheme.dark() : CarePlusTheme.light(),
          home: Builder(builder: (c) {
            ctx = c;
            return const Scaffold();
          }),
        ));
        for (final selected in [false, true]) {
          final c = SelectableChip.colorsFor(ctx, selected: selected);
          expect(_contrast(c.foreground, c.background), greaterThanOrEqualTo(4.5),
              reason: 'label vs fill, selected=$selected');
        }
        final off = SelectableChip.colorsFor(ctx, selected: false);
        final on = SelectableChip.colorsFor(ctx, selected: true);
        expect(on.background, isNot(off.background)); // states are distinguishable
        expect(on.border, isNot(off.border));
      });
    }

    testWidgets('tapping a trade toggles it and announces the selected state', (t) async {
      await _pump(t, deferred: false);
      final chip = find.widgetWithText(SelectableChip, 'Chimney');
      expect(t.getSemantics(chip).flagsCollection.isSelected, isNot(equals(true)));
      await t.tap(chip);
      await t.pump();
      expect(find.descendant(of: chip, matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    });
  });

  group('documents', () {
    testWidgets('picking a photo marks it ready to upload, not uploaded', (t) async {
      final l = await _pump(t,
          existing: _existing(), deferred: false, picks: [_img('front.jpg')]);
      await _tapDoc(t, 'doc-aadhar-front');
      expect(find.text('front.jpg'), findsOneWidget);
      expect(find.text(l.docStatusReady), findsOneWidget);
      expect(find.text(l.docStatusOnFile), findsNothing);
    });

    testWidgets('an existing server document is shown as on file', (t) async {
      final l = await _pump(t,
          existing: {..._existing(), 'panDocumentUrl': 'https://storage.example/pan.jpg'},
          deferred: false);
      expect(find.text(l.docStatusOnFile), findsOneWidget);
    });

    testWidgets('production: a failed upload blocks submission and says why', (t) async {
      final sent = <Map<String, dynamic>>[];
      final l = await _pump(t,
          existing: {
            ..._existing(),
            'aadharDocumentBackUrl': 'https://storage.example/back.jpg',
            'panDocumentUrl': 'https://storage.example/pan.jpg',
          },
          deferred: false,
          sent: sent,
          uploads: _FakeUploads(failKinds: {'aadhar_document'}),
          picks: [_img('front.jpg')]);
      await _tapDoc(t, 'doc-aadhar-front');
      await _save(t, l);
      expect(sent, isEmpty, reason: 'nothing may be submitted when a required upload failed');
      expect(find.text(l.docStatusFailed), findsOneWidget);
      expect(find.textContaining("Photo storage isn't set up"), findsWidgets);
    });

    testWidgets('staging: failure offers to carry on, and nothing is claimed uploaded', (t) async {
      final sent = <Map<String, dynamic>>[];
      final l = await _pump(t,
          existing: _existing(),
          deferred: true,
          sent: sent,
          uploads: _FakeUploads(failKinds: {'aadhar_document'}),
          picks: [_img('front.jpg')]);
      await _tapDoc(t, 'doc-aadhar-front');
      await _save(t, l);
      expect(find.byKey(const Key('upload-failed-dialog')), findsOneWidget);
      expect(sent, isEmpty);

      await t.tap(find.text(l.docUploadFailedCancel));
      await _settleBriefly(t);
      expect(sent, isEmpty, reason: 'cancelling must not submit');

      await _save(t, l);
      await t.tap(find.byKey(const Key('submit-without-document')));
      await _settleBriefly(t);
      expect(sent, hasLength(1));
      expect(sent.single.containsKey('aadharDocumentUrl'), isFalse,
          reason: 'no URL may be invented for a document that did not upload');
    });

    testWidgets('a successful upload sends the stored URL', (t) async {
      final sent = <Map<String, dynamic>>[];
      final uploads = _FakeUploads();
      final l = await _pump(t,
          existing: _existing(),
          deferred: true,
          sent: sent,
          uploads: uploads,
          picks: [_img('pan.jpg')]);
      await _tapDoc(t, 'doc-pan');
      await _save(t, l);
      expect(uploads.attempted, ['pan_document']);
      expect(sent.single['panDocumentUrl'], 'https://storage.example/pan_document.jpg');
    });

    testWidgets('the picker offers camera and gallery', (t) async {
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold();
        }),
      ));
      pickDocumentImage(ctx); // opens the source sheet (nothing is picked in a test)
      await t.pumpAndSettle();
      expect(find.byKey(const Key('doc-source-camera')), findsOneWidget);
      expect(find.byKey(const Key('doc-source-gallery')), findsOneWidget);
    });
  });

  group('vehicle registration', () {
    testWidgets('an invalid number is rejected and nothing is submitted', (t) async {
      final sent = <Map<String, dynamic>>[];
      final l = await _pump(t, existing: _existing(), deferred: true, sent: sent);
      await t.ensureVisible(find.byKey(const Key('vehicle-registration-field')));
      await t.enterText(find.byKey(const Key('vehicle-registration-field')), '1234');
      await _save(t, l);
      expect(sent, isEmpty);
      expect(find.text(l.applyVehicleInvalid), findsWidgets);
    });

    testWidgets('a valid number is normalised before it is sent', (t) async {
      final sent = <Map<String, dynamic>>[];
      final l = await _pump(t, existing: _existing(), deferred: true, sent: sent);
      await t.ensureVisible(find.byKey(const Key('vehicle-registration-field')));
      await t.enterText(find.byKey(const Key('vehicle-registration-field')), 'mh 31 ab 1234');
      await _save(t, l);
      expect(sent.single['vehicleRegistration'], 'MH31AB1234');
    });

    testWidgets('no number typed means the field is not sent at all', (t) async {
      final sent = <Map<String, dynamic>>[];
      final l = await _pump(t, existing: _existing(), deferred: true, sent: sent);
      await _save(t, l);
      expect(sent.single.containsKey('vehicleRegistration'), isFalse);
    });

    testWidgets('a saved number prefills in its display form', (t) async {
      await _pump(t,
          existing: {..._existing(), 'vehicleRegistration': 'MH31AB1234'}, deferred: true);
      expect(find.text('MH 31 AB 1234'), findsOneWidget);
    });

    testWidgets('a server that does not echo the field is reported, not assumed', (t) async {
      final l = await _pump(t,
          existing: _existing(),
          deferred: true,
          respond: (_) => {..._existing(), 'documentsDeferred': true}); // old server: no key
      await t.ensureVisible(find.byKey(const Key('vehicle-registration-field')));
      await t.enterText(find.byKey(const Key('vehicle-registration-field')), 'MH31AB1234');
      await _save(t, l);
      expect(find.text(l.applyVehicleNotSaved), findsOneWidget);
    });
  });

  group('vehicle registration helper', () {
    test('normalises and validates like the server', () {
      expect(normalizeVehicleRegistration('mh-12 de 1433'), 'MH12DE1433');
      expect(normalizeVehicleRegistration('DL1SAB1234'), 'DL1SAB1234');
      expect(normalizeVehicleRegistration('22 BH 1234 AA'), '22BH1234AA');
      for (final bad in ['', '1234', 'MH31', 'MH31AB12345', '<script>', 'MH31AB123\$']) {
        expect(normalizeVehicleRegistration(bad), isNull, reason: bad);
      }
      expect(formatVehicleRegistration('MH31AB1234'), 'MH 31 AB 1234');
    });
  });
}
