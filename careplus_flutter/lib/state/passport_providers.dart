import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/passport_client.dart';
import '../data/models.dart';
import 'providers.dart';

final passportClientProvider =
    Provider<PassportClient>((ref) => PassportClient());

/// The signed-in customer's Kitchen Passport. Failures surface as a
/// [PassportFailure] error so the screen can show the right retry state.
final kitchenPassportProvider =
    FutureProvider.autoDispose<KitchenPassport>((ref) async {
  final r = await ref.watch(passportClientProvider).overview();
  if (!r.ok) throw r.failure!;
  return r.passport!;
});

/// The customer's open (not completed, not cancelled) bookings — the
/// Passport's "Requests" view. Real bookings only; it follows whatever
/// repository the app is using.
final passportRequestsProvider = Provider.autoDispose<List<Booking>>((ref) {
  // The repository object itself never changes when bookings load or change,
  // so also watch the refresh signal it bumps (see apiRepositoryProvider's
  // onBookingsChanged) — otherwise the count would stay stale.
  ref.watch(bookingsRefreshProvider);
  return ref.watch(repositoryProvider).bookings();
});
