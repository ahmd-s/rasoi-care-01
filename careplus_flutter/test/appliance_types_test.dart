import 'dart:io';

import 'package:care_plus/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every appliance type has a real photo file', () {
    for (final a in Appliance.values) {
      if (a != Appliance.checkup) expect(a.types, isNotEmpty, reason: a.name);
      for (final t in a.types) {
        expect(File(t.asset).existsSync(), isTrue, reason: '${a.name}: ${t.asset}');
      }
    }
  });
}
