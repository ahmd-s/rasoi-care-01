import 'dart:io';

import 'package:care_plus_partner/data/auth/firebase_auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression coverage for the sign-in failure shown in the field: a
/// Firebase-hosted web page (`<project>.firebaseapp.com/__/auth/handler`)
/// reporting "Unable to process request due to missing initial state".
///
/// That page belongs to Firebase Authentication. The Android SDK opens it in
/// a browser tab when it cannot attest the build (phone verification's
/// reCAPTCHA fallback); neither app uses signInWithRedirect/Popup. When it
/// fails the app can only receive one of the codes below (or nothing), so the
/// message must be actionable, must never echo Firebase's own text, and the
/// fix must never be to weaken verification.
void main() {
  FirebaseAuthException fe(String code, {String? message}) =>
      FirebaseAuthException(code: code, message: message);

  group('browser-step failures', () {
    for (final code in ['web-storage-unsupported', 'web-internal-error', 'internal-error']) {
      test('$code tells the person what to do and carries the code', () {
        final m = friendlyAuthMessage(fe(code,
            message: 'Unable to process request due to missing initial state. sessionStorage'));
        expect(m, contains('browser step'));
        expect(m, contains('default browser'));
        expect(m, contains(code));
        expect(m.toLowerCase(), isNot(contains('initial state')));
        expect(m.toLowerCase(), isNot(contains('sessionstorage')));
      });
    }

    test('a cancelled browser step is described as cancelled', () {
      expect(friendlyAuthMessage(fe('web-context-canceled')), contains('cancelled'));
    });

    test('app-verification failures still point at the build fingerprint', () {
      for (final code in ['app-not-authorized', 'missing-client-identifier', 'captcha-check-failed']) {
        final m = friendlyAuthMessage(fe(code));
        expect(m, contains('fingerprint'));
        expect(m, contains(code));
      }
    });
  });

  group('existing messages are unchanged', () {
    test('code, number and rate-limit messages', () {
      expect(friendlyAuthMessage(fe('invalid-verification-code')), contains("doesn't match"));
      expect(friendlyAuthMessage(fe('invalid-phone-number')), contains('valid phone number'));
      expect(friendlyAuthMessage(fe('too-many-requests')), contains('Too many attempts'));
    });

    test('an unknown code never leaks Firebase\'s own message text', () {
      final m = friendlyAuthMessage(fe('some-new-code', message: 'secret internal detail /uid-1'));
      expect(m, contains('some-new-code'));
      expect(m, isNot(contains('secret')));
    });
  });

  group('Google sign-in platform errors', () {
    test('DEVELOPER_ERROR (code 10) explains that the build is not registered', () {
      final m = friendlyGoogleSignInMessage(PlatformException(
          code: 'sign_in_failed',
          message: 'com.google.android.gms.common.api.ApiException: 10: '));
      expect(m, contains('signing certificate'));
      expect(m, contains('DEVELOPER_ERROR'));
    });

    test('cancel and network errors are mapped, others carry only the code', () {
      expect(friendlyGoogleSignInMessage(PlatformException(code: 'sign_in_canceled')),
          'Sign-in cancelled.');
      expect(friendlyGoogleSignInMessage(PlatformException(code: 'network_error')),
          contains('internet'));
      final other = friendlyGoogleSignInMessage(
          PlatformException(code: 'weird', message: 'package com.example secret'));
      expect(other, contains('weird'));
      expect(other, isNot(contains('secret')));
    });
  });

  group('security is not weakened to hide the error', () {
    test('no source file disables app verification or switches to a redirect flow', () {
      final forbidden = [
        'appVerificationDisabledForTesting',
        'signInWithRedirect',
        'signInWithPopup',
        'forceRecaptchaFlow',
      ];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        for (final word in forbidden) {
          expect(source.contains(word), isFalse, reason: '$word found in ${entity.path}');
        }
      }
    });
  });
}
