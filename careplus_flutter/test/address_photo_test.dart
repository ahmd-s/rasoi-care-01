import 'dart:io';

import 'package:care_plus/core/theme/care_plus_theme.dart';
import 'package:care_plus/data/firebase/firestore_user_profile_service.dart';
import 'package:care_plus/data/models.dart';
import 'package:care_plus/features/booking/address_picker_screen.dart';
import 'package:care_plus/l10n/app_localizations.dart';
import 'package:care_plus/state/firestore_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// A stand-in for the platform camera/gallery: records which source the
/// customer chose and returns a real file (or nothing, as if cancelled).
class _FakePicker extends ImagePickerPlatform {
  _FakePicker(this.result);
  File? result;
  final sources = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    return result == null ? null : XFile(result!.path);
  }
}

/// Records what reaches the upload step, standing in for Firebase Storage.
class _FakeProfile extends UserProfileService {
  _FakeProfile({this.url = 'https://storage.example/address.jpg'});
  final String? url;
  final uploads = <File>[];
  final saved = <SavedAddress>[];

  @override
  Future<String?> uploadAddressPhoto(File file, String addressId) async {
    uploads.add(file);
    return url;
  }

  @override
  Future<void> addAddress(SavedAddress address) async => saved.add(address);
}

late Directory _tmp;
final _jpegBytes = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46, 0, 1];
File _photo(String name) => File('${_tmp.path}/$name')..writeAsBytesSync(_jpegBytes);

SavedAddress? _result;

Future<void> _pump(WidgetTester t, _FakeProfile profile) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  _result = null;
  await t.pumpWidget(ProviderScope(
    overrides: [userProfileServiceProvider.overrideWithValue(profile)],
    child: MaterialApp(
      theme: CarePlusTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              key: const Key('open-form'),
              onPressed: () async {
                _result = await Navigator.push<SavedAddress>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AddressDetailsScreen(
                            lat: 19.07, lng: 72.87, resolvedArea: 'Andheri')));
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.byKey(const Key('open-form')));
  await t.pumpAndSettle();
}

AppLocalizations _l(WidgetTester t) =>
    AppLocalizations.of(t.element(find.byType(AddressDetailsScreen)))!;

Finder get _preview => find.byWidgetPredicate((w) => w is Image && w.image is FileImage);

Future<void> _choose(WidgetTester t, String label) async {
  await t.tap(find.text(_l(t).addressDetailsAddPhoto));
  await t.pumpAndSettle();
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t) async {
  await t.enterText(find.byType(TextFormField).first, 'Flat 12B');
  await t.ensureVisible(find.text(_l(t).addressPickerSaveAddress));
  await t.tap(find.text(_l(t).addressPickerSaveAddress));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => _tmp = Directory.systemTemp.createTempSync('addr_photo'));
  tearDown(() => _tmp.deleteSync(recursive: true));

  testWidgets('the photo sheet offers both camera and gallery', (t) async {
    await _pump(t, _FakeProfile());
    await t.tap(find.text(_l(t).addressDetailsAddPhoto));
    await t.pumpAndSettle();
    expect(find.text(_l(t).addressDetailsTakePhoto), findsOneWidget);
    expect(find.text(_l(t).addressDetailsChooseGallery), findsOneWidget);
  });

  testWidgets('choosing from the gallery previews the picked image and uploads it with the address',
      (t) async {
    final picker = _FakePicker(_photo('gallery.jpg'));
    ImagePickerPlatform.instance = picker;
    final profile = _FakeProfile();
    await _pump(t, profile);
    await _choose(t, _l(t).addressDetailsChooseGallery);
    expect(picker.sources, [ImageSource.gallery]);
    expect(_preview, findsOneWidget);

    await _save(t);
    expect(profile.uploads, hasLength(1));
    expect(profile.uploads.single.path.endsWith('gallery.jpg'), isTrue);
    expect(profile.uploads.single.existsSync(), isTrue);
    expect(_result, isNotNull);
    expect(_result!.photoUrl, 'https://storage.example/address.jpg');
    expect(_result!.line, contains('Flat 12B'));
    expect(profile.saved.single.photoUrl, 'https://storage.example/address.jpg');
  });

  testWidgets('taking a photo with the camera goes through the same upload', (t) async {
    final picker = _FakePicker(_photo('camera.jpg'));
    ImagePickerPlatform.instance = picker;
    final profile = _FakeProfile();
    await _pump(t, profile);
    await _choose(t, _l(t).addressDetailsTakePhoto);
    expect(picker.sources, [ImageSource.camera]);
    expect(_preview, findsOneWidget);
    await _save(t);
    expect(profile.uploads.single.path.endsWith('camera.jpg'), isTrue);
    expect(_result!.photoUrl, isNotNull);
  });

  testWidgets('cancelling the picker adds no photo and nothing is uploaded', (t) async {
    ImagePickerPlatform.instance = _FakePicker(null);
    final profile = _FakeProfile();
    await _pump(t, profile);
    await _choose(t, _l(t).addressDetailsChooseGallery);
    expect(_preview, findsNothing);
    await _save(t);
    expect(profile.uploads, isEmpty);
    expect(_result, isNotNull);
    expect(_result!.photoUrl, isNull);
  });

  testWidgets('a removed photo is not uploaded', (t) async {
    ImagePickerPlatform.instance = _FakePicker(_photo('gallery.jpg'));
    final profile = _FakeProfile();
    await _pump(t, profile);
    await _choose(t, _l(t).addressDetailsChooseGallery);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(_preview, findsNothing);
    await _save(t);
    expect(profile.uploads, isEmpty);
  });

  testWidgets('an upload that fails is reported and the address is still saved without a photo',
      (t) async {
    ImagePickerPlatform.instance = _FakePicker(_photo('gallery.jpg'));
    final profile = _FakeProfile(url: null);
    await _pump(t, profile);
    await _choose(t, _l(t).addressDetailsChooseGallery);
    final l = _l(t);
    await t.enterText(find.byType(TextFormField).first, 'Flat 12B');
    await t.ensureVisible(find.text(l.addressPickerSaveAddress));
    await t.tap(find.text(l.addressPickerSaveAddress));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(l.addressDetailsPhotoUploadFailed), findsOneWidget);
    await t.pumpAndSettle();
    expect(_result, isNotNull);
    expect(_result!.photoUrl, isNull, reason: 'no URL may be invented for a failed upload');
  });
}
