import 'package:care_plus/data/api/api_repository.dart';
import 'package:care_plus/data/models.dart';
import 'package:care_plus/state/passport_providers.dart';
import 'package:care_plus/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Booking _b(String id, BookingStatus status) => Booking(
      id: id,
      title: 'Service $id',
      appliance: Appliance.chimney,
      status: status,
      whenLabel: 'Tomorrow',
      addressLabel: 'Home',
      totalPaise: 100,
    );

void main() {
  group('Passport Requests = the customer\'s open bookings', () {
    test('the repository default excludes completed and cancelled bookings', () {
      final repo = ApiRepository()
        ..debugSeedBookings([
          _b('S', BookingStatus.scheduled),
          _b('W', BookingStatus.onTheWay),
          _b('P', BookingStatus.inProgress),
          _b('D', BookingStatus.completed),
          _b('X', BookingStatus.cancelled),
        ]);
      expect([for (final b in repo.bookings()) b.id], ['S', 'W', 'P']);
    });

    test('with no bookings loaded yet there are no requests (never demo data)', () {
      expect(ApiRepository().bookings(), isEmpty);
    });

    test('the provider follows the repository and updates when bookings change', () async {
      final repo = ApiRepository()..debugSeedBookings([_b('S', BookingStatus.scheduled)]);
      final container = ProviderContainer(overrides: [
        apiRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      final seen = <List<String>>[];
      container.listen(passportRequestsProvider,
          (_, next) => seen.add([for (final b in next) b.id]),
          fireImmediately: true);
      expect(seen.last, ['S']);

      // A new booking lands (and one completes); the repository bumps the
      // refresh signal, exactly like apiRepositoryProvider's callback does.
      repo.debugSeedBookings([
        _b('S', BookingStatus.completed),
        _b('N', BookingStatus.scheduled),
      ]);
      container.read(bookingsRefreshProvider.notifier).state++;
      await container.pump();
      expect(seen.last, ['N']);
    });
  });
}
