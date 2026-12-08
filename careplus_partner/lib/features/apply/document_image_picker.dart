import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../l10n/l10n_extensions.dart';

/// KYC document photos keep fine print, so they use much lighter compression
/// than a casual profile photo (see TechApplyScreen).
const documentImageQuality = 95;

/// Asks where the photo should come from (camera or an existing file in the
/// gallery) and returns the chosen image, or null when cancelled or when the
/// platform has no camera/gallery to offer. Injectable so the form can be
/// tested without platform channels.
typedef DocumentImagePicker = Future<File?> Function(BuildContext context);

final documentImagePickerProvider =
    Provider<DocumentImagePicker>((ref) => pickDocumentImage);

Future<File?> pickDocumentImage(BuildContext context) async {
  final t = context.l10n;
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('doc-source-camera'),
          leading: const Icon(Icons.photo_camera_outlined),
          title: Text(t.docSourceCamera),
          onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
        ),
        ListTile(
          key: const Key('doc-source-gallery'),
          leading: const Icon(Icons.photo_library_outlined),
          title: Text(t.docSourceGallery),
          onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (source == null) return null;
  try {
    final picked = await ImagePicker()
        .pickImage(source: source, imageQuality: documentImageQuality);
    return picked == null ? null : File(picked.path);
  } catch (_) {
    // No camera, permission refused, or the picker failed — the caller keeps
    // showing the document as not provided; nothing is claimed.
    return null;
  }
}

/// Android may destroy the activity while the camera is in front (low memory);
/// the photo is then delivered here instead of to the pending pick. Returns
/// null when there is nothing to recover or off Android.
Future<File?> recoverLostDocumentImage() async {
  if (!Platform.isAndroid) return null;
  try {
    final lost = await ImagePicker().retrieveLostData();
    final file = lost.file;
    if (lost.isEmpty || file == null) return null;
    return File(file.path);
  } catch (_) {
    return null;
  }
}
