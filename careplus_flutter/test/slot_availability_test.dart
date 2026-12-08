import 'package:care_plus/state/providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 12, 8);

  test('start times every 30 minutes from 9:00 AM to 7:00 PM', () {
    expect(visitStartTimes.first, '9:00 AM');
    expect(visitStartTimes[1], '9:30 AM');
    expect(visitStartTimes.contains('12:00 PM'), isTrue);
    expect(visitStartTimes.last, '7:00 PM');
    expect(visitStartTimes.length, 21);
  });

  test('times that have passed are closed', () {
    final now = DateTime(2026, 12, 8, 13, 18);
    expect(slotIsOpen(day, '1:00 PM', now: now), isFalse);
    expect(slotIsOpen(day, '1:30 PM', now: now), isTrue);
    expect(firstOpenSlot(day, now: now), '1:30 PM');
  });

  test('after 7:00 PM nothing is left today', () {
    final now = DateTime(2026, 12, 8, 19, 5);
    expect(firstOpenSlot(day, now: now), isNull);
    expect(firstOpenSlot(day.add(const Duration(days: 1)), now: now), '9:00 AM');
  });
}
