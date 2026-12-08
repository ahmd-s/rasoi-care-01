import 'package:care_plus/state/providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 12, 6);

  test('slots that already started (or start within 30 min) are closed', () {
    final now = DateTime(2026, 12, 6, 13, 18);
    expect(slotIsOpen(day, '10:00 – 11:30 am', now: now), isFalse);
    expect(slotIsOpen(day, '1:00 – 2:30 pm', now: now), isFalse);
    expect(slotIsOpen(day, '2:30 – 4:00 pm', now: now), isTrue);
    expect(firstOpenSlot(day, now: now), '2:30 – 4:00 pm');
  });

  test('after the last slot nothing is open today', () {
    final now = DateTime(2026, 12, 6, 17, 10);
    expect(firstOpenSlot(day, now: now), isNull);
    expect(firstOpenSlot(day.add(const Duration(days: 1)), now: now), '10:00 – 11:30 am');
  });
}
