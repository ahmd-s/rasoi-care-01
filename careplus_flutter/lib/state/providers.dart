// Riverpod wiring. The repository provider is the single place you change to
// go from mock data to Firebase.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/biometric_service.dart';
import '../data/models.dart';
import '../data/mock_repository.dart';
import '../data/api/api_repository.dart';
import 'firestore_providers.dart';

/// Bumped every time [ApiRepository]'s real-booking cache changes (initial
/// fetch lands, or a new booking is created), so screens that read
/// `repo.bookings()` can `ref.watch` this to pick up the change — see
/// BookingsScreen in lib/features/account/account_screens.dart.
final bookingsRefreshProvider = StateProvider<int>((ref) => 0);

/// Bumped every time [ApiRepository]'s real Care Coins balance changes
/// (initial fetch lands, or a redemption succeeds) — see [pricingProvider],
/// which watches this to recompute the checkout total.
final coinsRefreshProvider = StateProvider<int>((ref) => 0);

/// The concrete repository, exposed separately from [repositoryProvider] so
/// call sites that need to *write* (creating a booking) can reach methods
/// outside the read-only [CareRepository] interface — e.g. PaymentScreen in
/// lib/features/booking/booking_screens.dart.
final apiRepositoryProvider = Provider<ApiRepository>((ref) {
  return ApiRepository(
    onBookingsChanged: () => ref.read(bookingsRefreshProvider.notifier).state++,
    onCoinsChanged: () => ref.read(coinsRefreshProvider.notifier).state++,
  );
});

/// Swap the provider built here to change data sources — nothing else moves.
/// [ApiRepository] wraps a [MockRepository] for everything except bookings,
/// which come from the real Flask+SQLite backend — see lib/data/api.
final repositoryProvider =
    Provider<CareRepository>((ref) => ref.watch(apiRepositoryProvider));

/// The addresses screens actually show: real ones saved through the map
/// picker's address-details step (SelectLocationScreen's "Saved
/// addresses"), falling back to the single address collected at signup
/// only if nothing's been explicitly saved yet. No more hardcoded demo
/// "Home"/"Parents" entries for every customer.
final savedAddressesProvider = Provider<List<SavedAddress>>((ref) {
  final repo = ref.watch(repositoryProvider);
  final profile = ref.watch(userProfileStreamProvider).valueOrNull;
  if (profile != null && profile.addresses.isNotEmpty) {
    return profile.addresses;
  }
  final signupAddress = (profile != null && profile.address.isNotEmpty)
      ? [SavedAddress('a_signup', 'Home', profile.address, '🏠', profile.lat, profile.lng)]
      : const <SavedAddress>[];
  return [...signupAddress, ...repo.addresses()];
});

/// Which of [savedAddressesProvider]'s entries the Home screen's "Serving"
/// header shows — null means "use the first one" (the real signup address,
/// when there is one). Set by tapping an entry in HomeScreen's location
/// sheet; previously that sheet closed without recording the tap at all, so
/// the header stayed on its hardcoded text no matter what you picked.
final selectedAddressIdProvider = StateProvider<String?>((ref) => null);

/// A map-picked address that isn't part of [savedAddressesProvider]'s list
/// (the signup address / repo.addresses()) — set when HomeScreen's location
/// sheet sends someone through the real AddressPickerScreen. Previously
/// "Use current location" there just closed the sheet with nothing wired
/// behind it, so no pick ever reached the Home screen no matter what was
/// chosen.
final homeAddressOverrideProvider = StateProvider<SavedAddress?>((ref) => null);

/// App-wide light/dark toggle. Persist to shared_preferences in production.
final themeModeProvider = NotifierProvider<ThemeModeVM, ThemeMode>(ThemeModeVM.new);

class ThemeModeVM extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;
  void toggle() =>
      state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  set(ThemeMode m) => state = m;
}

/// The app's display language — a real, persisted device preference, not
/// just a menu row. Defaults to the device's own language when it's one we
/// support (English/Hindi/Marathi today), else falls back to English,
/// until the real stored choice (if any) loads. Data that actually came
/// from the server — a customer's name, an address someone typed — is
/// never translated; only this app's own UI chrome changes.
final localeProvider = NotifierProvider<LocaleVM, Locale>(LocaleVM.new);

const supportedLocales = [Locale('en'), Locale('hi'), Locale('mr')];

class LocaleVM extends Notifier<Locale> {
  static const _key = 'app_locale';

  @override
  Locale build() {
    _load();
    return const Locale('en');
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    if (stored != null) {
      final match = supportedLocales.where((l) => l.languageCode == stored);
      if (match.isNotEmpty) {
        state = match.first;
        return;
      }
    }
    final deviceCode = PlatformDispatcher.instance.locale.languageCode;
    final deviceMatch = supportedLocales.where((l) => l.languageCode == deviceCode);
    if (deviceMatch.isNotEmpty) state = deviceMatch.first;
  }

  Future<void> set(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, locale.languageCode);
  }
}

/// Fingerprint/face unlock — see BiometricService for what "enabled" means
/// on top of just "the phone has biometric hardware".
final biometricServiceProvider =
    Provider<BiometricService>((ref) => BiometricService());

/// Whether this account has actually turned biometric login on — offered
/// once right after sign-up and toggleable in Account > Preferences.
/// Defaults to off until the real stored value (if any) loads.
final biometricEnabledProvider =
    NotifierProvider<BiometricEnabledVM, bool>(BiometricEnabledVM.new);

class BiometricEnabledVM extends Notifier<bool> {
  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    state = await ref.read(biometricServiceProvider).isEnabled();
  }

  Future<void> set(bool value) async {
    state = value;
    await ref.read(biometricServiceProvider).setEnabled(value);
  }
}

/// Whether this device actually has usable biometric hardware — gates
/// whether Account > Preferences even shows the biometric login row.
final biometricSupportedProvider = FutureProvider<bool>(
  (ref) => ref.watch(biometricServiceProvider).isDeviceSupported(),
);

/// Live ETA for a tracked booking.
final etaProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, bookingId) => ref.watch(repositoryProvider).etaStream(bookingId),
);

// ---------------------------------------------------------------------------
// Booking draft — one immutable object carried across the four booking steps.
// The View reads it; intents mutate it. This is the MVVM "one state object per
// flow" pattern from the build spec.
// ---------------------------------------------------------------------------

/// Maps SlotScreen's fixed slot labels to their real start time — the set
/// of choices is a small closed list (see SlotScreen._am/_pm), so this is
/// safe as a literal lookup rather than parsing the label text.
/// Visit start times, as in carepoint-preview: every 30 minutes from
/// 9:00 AM to 7:00 PM ("9:00 AM" -> (9, 0)).
final Map<String, (int, int)> _slotStartTimes = {
  for (var i = 0; i < 21; i++)
    _slotLabel(9 + i ~/ 2, i.isOdd ? 30 : 0): (9 + i ~/ 2, i.isOdd ? 30 : 0),
};

String _slotLabel(int hour, int minute) =>
    '${hour % 12 == 0 ? 12 : hour % 12}:${minute.toString().padLeft(2, '0')} '
    '${hour < 12 ? 'AM' : 'PM'}';

/// All start times of a day, in order (for the slot picker).
List<String> get visitStartTimes => _slotStartTimes.keys.toList();

/// A start time can still be booked if it is later than now.
/// Used to grey out today's slots that have already started or passed.
bool slotIsOpen(DateTime day, String slot, {DateTime? now}) {
  final t = _slotStartTimes[slot];
  if (t == null) return false;
  final start = DateTime(day.year, day.month, day.day, t.$1, t.$2);
  return start.isAfter(now ?? DateTime.now());
}

/// The earliest bookable slot on [day], or null when none is left.
String? firstOpenSlot(DateTime day, {DateTime? now}) {
  for (final slot in _slotStartTimes.keys) {
    if (slotIsOpen(day, slot, now: now)) return slot;
  }
  return null;
}

class BookingDraft {
  const BookingDraft({
    this.services = const [],
    this.issues = const [],
    this.notes = '',
    this.variantId,
    this.day = 'Sat 25 Jul',
    this.slot = '10:00 – 11:30 am',
    this.dayDate,
    this.addressId = 'a_home',
    this.pickedAddress,
    this.directions = '',
    this.useCoins = false,
    this.paymentId = 'upi',
  });

  /// Every service the customer added on the service-detail screen —
  /// previously a single `ServiceItem?`, which silently dropped the first
  /// pick the moment a second one was tapped even though its "Add"/"Added"
  /// button language implied you could add more than one.
  final List<ServiceItem> services;
  final List<Issue> issues;
  final String notes;

  /// The appliance type picked for this booking; the server prices the
  /// services by it (see app.py _service_price_for_variant).
  final String? variantId;
  final String day;
  final String slot;

  /// The real calendar date [day] displays (midnight, local time) — kept
  /// alongside the display label since that label ("Today", "Mon" — see
  /// SlotScreen._days) can't be parsed back into a real date reliably.
  /// Combined with [slot] via [_slotStartTimes] to produce [scheduledAt].
  /// Null until BookingDraftVM.start() sets it to today's real date; a
  /// DateTime literal can't be a const default, so this can't default to
  /// one directly in the constructor above.
  final DateTime? dayDate;
  final String addressId;

  /// A one-off address confirmed through the map picker
  /// (AddressPickerScreen), carrying real lat/lng — not part of
  /// `repo.addresses()`'s canned list, so it's threaded through the draft
  /// directly instead. [addressId] is set to match its id whenever this is
  /// set, so the existing "which card is selected" comparisons in
  /// AddressScreen keep working unchanged.
  final SavedAddress? pickedAddress;

  /// Free-text the customer actually typed on the address step — sent to
  /// the backend and shown to the technician as-is. Previously a
  /// hardcoded, non-editable "Gate code 4402, lift on the left" that every
  /// customer's job showed regardless of their real address, and that
  /// wasn't wired to the backend even if you could have edited it.
  final String directions;

  /// Whether the customer opted to redeem their real Care Coins balance at
  /// checkout — see [pricingProvider], which caps the actual redemption at
  /// whatever's really available and really needed.
  final bool useCoins;

  /// Which "Pay with" option is highlighted on checkout — display only,
  /// see [PaymentMethod]'s doc comment. Never read by booking creation.
  final String paymentId;

  /// The real, unmodified total of what was actually selected — no
  /// invented visit fee, coupon, loyalty-coin discount, or GST used to be
  /// layered on top of this by default (CARE30 was even pre-applied),
  /// none of which reflected an actual pricing or tax policy. Used for the
  /// pre-checkout cart preview; [pricingProvider] computes the real
  /// payable total shown at checkout.
  int get totalPaise => services.fold(0, (sum, s) => sum + s.pricePaise);

  /// A real timestamp for the chosen day+slot, for the backend's
  /// time-based cancellation policy (see app.py's _cancellation_fee_for).
  /// Null if [slot] somehow isn't one of SlotScreen's fixed choices.
  DateTime? get scheduledAt {
    final date = dayDate;
    final time = _slotStartTimes[slot];
    if (date == null || time == null) return null;
    return DateTime(date.year, date.month, date.day, time.$1, time.$2);
  }

  BookingDraft copyWith({
    List<ServiceItem>? services,
    List<Issue>? issues,
    String? notes,
    String? day,
    String? slot,
    DateTime? dayDate,
    String? addressId,
    SavedAddress? pickedAddress,
    String? directions,
    bool? useCoins,
    String? paymentId,
  }) =>
      BookingDraft(
        services: services ?? this.services,
        issues: issues ?? this.issues,
        notes: notes ?? this.notes,
        variantId: variantId,
        day: day ?? this.day,
        slot: slot ?? this.slot,
        dayDate: dayDate ?? this.dayDate,
        addressId: addressId ?? this.addressId,
        pickedAddress: pickedAddress ?? this.pickedAddress,
        directions: directions ?? this.directions,
        useCoins: useCoins ?? this.useCoins,
        paymentId: paymentId ?? this.paymentId,
      );
}

// ---------------------------------------------------------------------------
// Checkout pricing — visit fee, an auto-applied coupon above a real
// threshold, real 18% GST, and (optionally) real Care Coins redemption.
// Every figure here is a fixed, disclosed business rule, not an invented
// number: ₹49 visit fee, ₹200 off once the pre-GST subtotal passes ₹1,700,
// 18% GST (the standard rate for services in India), 1 Care Coin = ₹1,
// earned server-side at 2% of a booking's real total once it's actually
// completed (see advance_booking in app.py) and redeemed server-side via
// POST /api/me/coins/redeem right before checkout creates the booking(s).
// ---------------------------------------------------------------------------
const kVisitFeePaise = 4900;
const kCouponThresholdPaise = 170000;
const kCouponDiscountPaise = 20000;
const kGstRate = 0.18;

class PricingBreakdown {
  const PricingBreakdown({
    required this.subtotalPaise,
    required this.platformFeePaise,
    required this.gstPaise,
    required this.coinsRedeemed,
    required this.grandTotalPaise,
    this.quoteRequired = false,
  });
  final int subtotalPaise;
  final int platformFeePaise;
  final int gstPaise;

  /// Whole coins (= rupees) actually redeemed — capped at both the real
  /// balance and what's left to pay, so this can never exceed either.
  final int coinsRedeemed;
  final int grandTotalPaise;

  /// A quote-only service (refrigerator/RO request): fee and GST are
  /// calculated once the technician quotes.
  final bool quoteRequired;
}

/// Platform fee by service subtotal before GST, in rupees — same tiers as
/// the server (app.py PLATFORM_FEE_TIERS) and carepoint-preview.
const kPlatformFeeTiers = [(0, 38), (200, 69), (1000, 89)];

int platformFeeRupees(int subtotalRupees) {
  if (subtotalRupees <= 0) return 0; // quote-only: charged once quoted
  var fee = 0;
  for (final (minimum, tierFee) in kPlatformFeeTiers) {
    if (subtotalRupees >= minimum) fee = tierFee;
  }
  return fee;
}

/// Service charges + platform fee + 18% GST on both. Whole rupees, GST
/// rounded half up — identical to the server's _cart_charges, so the
/// checkout total always equals what is actually charged.
PricingBreakdown computePricing(
  List<ServiceItem> services, {
  required bool useCoins,
  required int coinsBalance,
}) {
  final subtotal = services.fold(0, (sum, s) => sum + s.pricePaise) ~/ 100;
  final fee = platformFeeRupees(subtotal);
  final gst = ((subtotal + fee) * 18 + 50) ~/ 100;
  final beforeCoins = subtotal + fee + gst;
  final coinsRedeemed = useCoins ? coinsBalance.clamp(0, beforeCoins) : 0;
  return PricingBreakdown(
    subtotalPaise: subtotal * 100,
    platformFeePaise: fee * 100,
    gstPaise: gst * 100,
    coinsRedeemed: coinsRedeemed,
    grandTotalPaise: (beforeCoins - coinsRedeemed) * 100,
    quoteRequired: services.isNotEmpty && services.every((s) => s.quoteRequired),
  );
}

/// The real checkout total for the current [bookingDraftProvider], factoring
/// in the visit fee, auto-coupon, GST, and any Care Coins redemption —
/// recomputed whenever the draft or the real coins balance changes.
final pricingProvider = Provider<PricingBreakdown>((ref) {
  final draft = ref.watch(bookingDraftProvider);
  ref.watch(coinsRefreshProvider);
  final coinsBalance = ref.watch(apiRepositoryProvider).coinsBalance ?? 0;
  return computePricing(draft.services, useCoins: draft.useCoins, coinsBalance: coinsBalance);
});

final bookingDraftProvider =
    NotifierProvider<BookingDraftVM, BookingDraft>(BookingDraftVM.new);

/// The appliance type picked in the "Which type do you have?" popup, if
/// any — added to the booking notes so the technician knows what to bring.
/// Holds the type's id (e.g. 'chimney-touch-panel').
final selectedApplianceTypeProvider = StateProvider<String?>((ref) => null);

class BookingDraftVM extends Notifier<BookingDraft> {
  @override
  BookingDraft build() => const BookingDraft();

  void start(List<ServiceItem> services, {ApplianceType? variant}) {
    if (services.isEmpty) return;
    final issues = ref.read(repositoryProvider).issuesFor(services.first.appliance);
    // Matches the label SlotScreen builds for its "Today" chip — so that
    // chip shows selected by default instead of the flow opening on a
    // mismatched, permanently-stale hardcoded date.
    // Default to the earliest slot that is still open — today if one is
    // left, otherwise tomorrow — never a time that has already passed.
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final todaySlot = firstOpenSlot(todayDate, now: now);
    final dayDate = todaySlot != null ? todayDate : todayDate.add(const Duration(days: 1));
    final dayLabel = todaySlot != null
        ? 'Today ${DateFormat('d MMM').format(now)}'
        : '${DateFormat('E').format(dayDate)} ${DateFormat('d MMM').format(dayDate)}';
    state = BookingDraft(
      services: services,
      issues: issues,
      day: dayLabel,
      dayDate: dayDate,
      slot: todaySlot ?? _slotStartTimes.keys.first,
      notes: variant == null ? '' : 'Appliance type: ${variant.label}',
      variantId: variant?.id,
    );
  }

  void toggleIssue(int i) {
    final next = [...state.issues];
    next[i] = next[i].copyWith(selected: !next[i].selected);
    state = state.copyWith(issues: next);
  }

  void setNotes(String v) => state = state.copyWith(notes: v);

  /// [dayDate] is the real calendar date for [day] — pass it when the day
  /// tile itself changed (see SlotScreen); omit it when only the slot
  /// changed, so the day's real date carries over unchanged.
  void setSlot(String day, String slot, {DateTime? dayDate}) =>
      state = state.copyWith(day: day, slot: slot, dayDate: dayDate);
  void setAddress(String id) => state = state.copyWith(addressId: id);

  /// Called when the map picker (or its no-Maps-configured fallback form)
  /// confirms a new address — selects it immediately, same as tapping an
  /// existing `repo.addresses()` card.
  void setPickedAddress(SavedAddress address) =>
      state = state.copyWith(addressId: address.id, pickedAddress: address);
  void setDirections(String v) => state = state.copyWith(directions: v);
  void toggleUseCoins() => state = state.copyWith(useCoins: !state.useCoins);
  void setPayment(String id) => state = state.copyWith(paymentId: id);
}

// ---------------------------------------------------------------------------
// Rasoi Care Shop cart — productId -> quantity. Lives at app scope (not
// scoped to ShopScreen's own State, which is where it used to live) purely
// so it survives navigating out of the Shop into the service-booking flow:
// that's what actually lets a cleaning kit and a booked repair visit land
// on the same "Review and pay" screen and the same bill (see PaymentScreen
// in lib/features/booking/booking_screens.dart), instead of needing two
// separate checkouts against two separate backends the way ShopPaymentScreen
// used to require. Cleared only once an order (or booking) actually goes
// through — never just by leaving the screen.
// ---------------------------------------------------------------------------
final shopCartProvider = NotifierProvider<ShopCartVM, Map<String, int>>(ShopCartVM.new);

class ShopCartVM extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  void setQty(String productId, int qty) {
    final next = Map<String, int>.from(state);
    if (qty <= 0) {
      next.remove(productId);
    } else {
      next[productId] = qty;
    }
    state = next;
  }

  void clear() => state = const {};
}
