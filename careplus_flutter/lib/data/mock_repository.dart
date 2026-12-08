// The repository interface is the seam between the app and its backend.
//
// Every screen depends on [CareRepository], never on a data source directly.
// [MockRepository] serves canned data so the app runs with no backend. To go
// live, write a FirestoreRepository that implements the same interface and
// swap the provider in lib/state/providers.dart — no screen changes.

import 'dart:async';
import 'models.dart';

abstract interface class CareRepository {
  List<ServiceItem> servicesFor(Appliance a);
  List<ServiceItem> catalog();
  List<Issue> issuesFor(Appliance a);
  ApplianceDetail applianceDetail(Appliance a);
  List<SavedAddress> addresses();
  List<PaymentMethod> paymentMethods();
  List<Booking> bookings({BookingStatus? status, bool completed = false});

  /// Look up a single booking (active or completed) by id, or null if it
  /// isn't in the currently loaded set. Used by the tracking screen to
  /// resolve the assigned technician's id for live location lookups — see
  /// TrackingScreen in lib/features/tracking/tracking_screen.dart.
  Booking? bookingById(String id);
  Technician get preferredTechnician;

  /// Simulated tracking feed. Emits an ETA (minutes) that counts down, so the
  /// tracking screen has something live to animate. Firestore version streams
  /// technicians/{id}/locations/live instead.
  Stream<int> etaStream(String bookingId);
}

class MockRepository implements CareRepository {
  static const _sandeep = Technician(
    id: 't_sandeep',
    name: 'Sandeep Pawar',
    initials: 'SP',
    rating: 4.94,
    jobsDone: 1860,
    years: 6,
    vehicle: 'MH15 CJ 8842',
  );

  @override
  Technician get preferredTechnician => _sandeep;

  @override
  List<ServiceItem> servicesFor(Appliance a) => switch (a) {
        Appliance.chimney => [
            ServiceItem(
              id: 'svc_chimney_filter_clean',
              appliance: a,
              title: 'Filter cleaning',
              blurb: 'Wash and refit the removable grease filters.',
              pricePaise: 49900,
              durationMin: 60,
              variantPricesPaise: const {
                'chimney-touch-panel': 44900,
                'chimney-push-button': 39900,
                'chimney-slanted': 49900,
              },
              included: const [
                'Remove, degrease, wash, and refit the removable grease filters.',
              ],
              notIncluded: 'Cleaning the chimney exterior, oil tray, blower, motor, or duct. Repairs and replacement parts.',
            ),
            ServiceItem(
              id: 'svc_chimney_steam_deep_clean',
              appliance: a,
              title: 'Steam cleaning',
              blurb: 'Steam-clean the exterior and wash the removable grease filters.',
              pricePaise: 69900,
              durationMin: 60,
              variantPricesPaise: const {
                'chimney-slanted': 69900,
              },
              included: const [
                'Steam-clean accessible exterior surfaces where the model allows it.',
                'Degrease, wash, and refit the removable grease filters.',
              ],
              notIncluded: 'Cleaning the oil tray, blower, motor, or duct, and dismantling internal parts. Repairs and replacement parts.',
            ),
            ServiceItem(
              id: 'svc_chimney_deep_clean_full',
              appliance: a,
              title: 'Deep cleaning',
              blurb: 'Degrease filters, the blower and reachable areas around the motor housing.',
              pricePaise: 129900,
              durationMin: 90,
              mostBooked: true,
              variantPricesPaise: const {
                'chimney-touch-panel': 134900,
                'chimney-slanted': 149900,
              },
              included: const [
                'Remove accessible components as needed to clean the blower and around the motor housing.',
                'Degrease filters, trays, and reachable interior and exterior surfaces.',
                'Reassemble and check suction and controls.',
              ],
              notIncluded: 'Motor repairs, replacement filters or parts, and inaccessible ductwork. Moving or reinstalling the chimney.',
            ),
            ServiceItem(
              id: 'svc_chimney_repair_visit',
              appliance: a,
              title: 'Repair',
              blurb: 'Find the cause of poor suction, unusual noise, or faulty lights and controls.',
              pricePaise: 19900,
              durationMin: 45,
              variantPricesPaise: const {
                'chimney-touch-panel': 19900,
                'chimney-push-button': 19900,
                'chimney-slanted': 19900,
              },
              included: const [
                'Troubleshoot issues with suction, lights, noise, or controls.',
                'Carry out the agreed repair and test the affected functions.',
              ],
              notIncluded: 'Deep cleaning and ductwork. Replacement motors, switches, lights, and other parts.',
            ),
            ServiceItem(
              id: 'svc_chimney_install',
              appliance: a,
              title: 'Installation',
              blurb: 'Fit your chimney at a prepared spot and test its controls and suction.',
              pricePaise: 69900,
              durationMin: 120,
              included: const [
                'Mount the chimney at a prepared location and connect it to existing compatible ducting and power.',
                'Check mounting, controls, and suction.',
              ],
              notIncluded: 'New ducts, brackets, or other installation materials. New electrical points, cabinet alterations, wall openings, and removal of an old chimney.',
            ),
          ],
        Appliance.hob => [
            ServiceItem(
              id: 'svc_hob_deep_clean_full',
              appliance: a,
              title: 'Cleaning',
              blurb: 'Degrease the hob surface, grates and burner caps, then check ignition.',
              pricePaise: 69900,
              durationMin: 60,
              mostBooked: true,
              included: const [
                'Clean removable grates, burner caps, and reachable burner surfaces.',
                'Degrease the hob surface and accessible areas around the controls, then check ignition.',
              ],
              notIncluded: 'Repairing ignition, valves, or gas lines, and replacing parts. Removing a built-in hob from the counter or cleaning inside sealed assemblies.',
            ),
            ServiceItem(
              id: 'svc_hob_repair_visit',
              appliance: a,
              title: 'Repair',
              blurb: 'Check ignition, flame or control problems and test the agreed repair.',
              pricePaise: 49900,
              durationMin: 45,
              included: const [
                'Troubleshoot ignition, burner flame, or control issues.',
                'Carry out the agreed repair and check the affected burners.',
              ],
              notIncluded: 'Deep cleaning and repairs to the household gas supply. Replacement igniters, valves, glass, and other parts.',
            ),
          ],
        Appliance.cooktop => [
            ServiceItem(
              id: 'svc_cooktop_deep_clean_full',
              appliance: a,
              title: 'Cleaning',
              blurb: 'Clean the cooktop surface, grates and removable burner parts.',
              pricePaise: 44900,
              durationMin: 60,
              mostBooked: true,
              variantPricesPaise: const {
                'cooktop-steel-2-burner': 34900,
                'cooktop-steel-3-burner': 34900,
                'cooktop-steel-4-burner': 34900,
              },
              included: const [
                'Clean the steel or glass-top surface, grates, and removable burner parts.',
                'Reassemble and check that each burner lights.',
              ],
              notIncluded: 'Repairs to burners, knobs, ignition, or cracked glass. Replacing parts or servicing the gas hose, regulator, or supply line.',
            ),
            ServiceItem(
              id: 'svc_cooktop_repair_visit',
              appliance: a,
              title: 'Repair',
              blurb: 'Find and repair agreed issues with the flame, ignition or knobs.',
              pricePaise: 39900,
              durationMin: 45,
              variantPricesPaise: const {
                'cooktop-steel-2-burner': 29900,
                'cooktop-steel-3-burner': 29900,
                'cooktop-steel-4-burner': 29900,
              },
              included: const [
                'Check burner flame, ignition, and knob operation.',
                'Carry out the agreed repair and check the affected burners.',
              ],
              notIncluded: 'Deep cleaning and work on the household gas supply. Replacement glass, burners, knobs, and other parts.',
            ),
          ],
        Appliance.dishwasher => [
            ServiceItem(
              id: 'svc_dishwasher_repair_visit',
              appliance: a,
              title: 'Repair',
              blurb: 'Check drainage, water intake, leaks or cycle errors and test the repair.',
              pricePaise: 79900,
              durationMin: 45,
              mostBooked: true,
              included: const [
                'Troubleshoot drainage, water intake, leaks, or cycle errors.',
                'Carry out the agreed repair and check the affected functions.',
              ],
              notIncluded: 'Deep cleaning, descaling, and work on household plumbing. Replacement hoses, pumps, racks, and other parts.',
            ),
          ],
        Appliance.microwave => [
            ServiceItem(
              id: 'svc_microwave_deep_clean_full',
              appliance: a,
              title: 'Cleaning',
              blurb: 'Clean reachable surfaces, door edges, and removable trays or racks.',
              pricePaise: 49900,
              durationMin: 60,
              mostBooked: true,
              included: const [
                'Clean reachable interior and exterior surfaces and the door edges.',
                'Clean removable trays, racks, or turntables as applicable.',
              ],
              notIncluded: 'Opening sealed electrical compartments or servicing heating components. Repairs, spare parts, and replacement trays or racks.',
            ),
            ServiceItem(
              id: 'svc_microwave_repair_visit',
              appliance: a,
              title: 'Repair',
              blurb: 'Check heating, controls, the door or turntable, depending on your model.',
              pricePaise: 39900,
              durationMin: 45,
              included: const [
                'Troubleshoot heating, controls, door, fan, or turntable problems as applicable.',
                'Carry out the agreed repair and test the affected functions.',
              ],
              notIncluded: 'Deep cleaning and work on the household power outlet. Replacement heating elements, magnetrons, control boards, and other parts.',
            ),
          ],
        Appliance.refrigerator => [
            ServiceItem(
              id: 'svc_fridge_service_request',
              appliance: a,
              title: 'Service request',
              blurb: 'Request an assessment and quote for cooling, leaking, noise or seal issues.',
              pricePaise: 0,
              durationMin: 45,
              quoteRequired: true,
              mostBooked: true,
              included: const [
                'Request an assessment for cooling, noise, leaking, or door seal issues.',
                'Review the proposed work and quote before approving any repair.',
              ],
              notIncluded: 'A fixed repair price. Refrigerant, parts, and any repair work are quoted separately.',
            ),
          ],
        Appliance.mixerGrinder => [
            ServiceItem(
              id: 'svc_mixer_grinder_diagnosis',
              appliance: a,
              title: 'Diagnosis',
              blurb: 'Check the motor, coupling and the jar or attachment with the issue.',
              pricePaise: 9900,
              durationMin: 30,
              mostBooked: true,
              included: const [
                'Check the motor, controls, coupling, and the jar or attachment with the reported issue.',
                'Explain the suspected fault and any recommended repair.',
              ],
              notIncluded: 'Repair, blade sharpening, deep cleaning, and replacement parts.',
            ),
            ServiceItem(
              id: 'svc_mixer_grinder_repair',
              appliance: a,
              title: 'Repair',
              blurb: 'Troubleshoot motor, control, coupling or jar problems and test the repair.',
              pricePaise: 34900,
              durationMin: 45,
              included: const [
                'Troubleshoot the motor, controls, coupling, or jar assembly.',
                'Carry out the agreed repair and check operation with the affected attachment.',
              ],
              notIncluded: 'Deep cleaning and blade sharpening. Replacement jars, blades, couplers, and other parts.',
            ),
          ],
        Appliance.purifier => [
            ServiceItem(
              id: 'svc_purifier_service_request',
              appliance: a,
              title: 'Service request',
              blurb: 'Request an assessment and quote for low water flow, leaks or purifier issues.',
              pricePaise: 0,
              durationMin: 45,
              quoteRequired: true,
              mostBooked: true,
              included: const [
                'Request an assessment for water flow, leaking, or purifier operation.',
                'Review the proposed work and quote before approving any repair or replacement.',
              ],
              notIncluded: 'A fixed repair price. Filters, membranes, sanitization, and plumbing changes are quoted separately.',
            ),
          ],
        Appliance.airFryer => [
            ServiceItem(
              id: 'svc_air_fryer_diagnosis',
              appliance: a,
              title: 'Diagnosis',
              blurb: 'Check heating, airflow, basket fit and manual or digital controls.',
              pricePaise: 9900,
              durationMin: 30,
              mostBooked: true,
              included: const [
                'Check heating, airflow, basket fit, and manual or digital controls.',
                'Explain the suspected fault and any recommended repair.',
              ],
              notIncluded: 'Repair, degreasing, and replacement parts.',
            ),
            ServiceItem(
              id: 'svc_air_fryer_repair',
              appliance: a,
              title: 'Repair',
              blurb: 'Troubleshoot heating, fan, timer or control faults and test the repair.',
              pricePaise: 34900,
              durationMin: 45,
              included: const [
                'Troubleshoot heating, fan, timer, or control problems.',
                'Carry out the agreed repair and test heating and the affected controls.',
              ],
              notIncluded: 'Deep cleaning and restoring damaged non-stick coatings. Replacement baskets, heating elements, fans, and other parts.',
            ),
          ],
        Appliance.induction => [
            ServiceItem(
              id: 'svc_induction_diagnosis',
              appliance: a,
              title: 'Diagnosis',
              blurb: 'Check error codes, controls and heating on your induction or infrared cooktop.',
              pricePaise: 9900,
              durationMin: 30,
              mostBooked: true,
              included: const [
                'Check controls, displayed errors, and heating response for the induction or infrared model.',
                'Explain the suspected fault and any recommended repair.',
              ],
              notIncluded: 'Repair, replacement parts, and household electrical work.',
            ),
            ServiceItem(
              id: 'svc_induction_repair',
              appliance: a,
              title: 'Repair',
              blurb: 'Find the cause of power, heating or control faults and test the repair.',
              pricePaise: 34900,
              durationMin: 45,
              included: const [
                'Troubleshoot heating, power, or control issues on the induction or infrared cooktop.',
                'Carry out the agreed repair and test the heating controls.',
              ],
              notIncluded: 'Installation and household wiring or socket repairs. Replacement glass, electronics, and other parts.',
            ),
          ],
        Appliance.juicer => [
            ServiceItem(
              id: 'svc_juicer_diagnosis',
              appliance: a,
              title: 'Diagnosis',
              blurb: 'Inspect the feed, strainer, drive and controls on your juicer.',
              pricePaise: 9900,
              durationMin: 30,
              mostBooked: true,
              included: const [
                'Inspect the feed, strainer, drive, and controls applicable to your juicer.',
                'Explain the suspected fault and any recommended repair.',
              ],
              notIncluded: 'Repair, deep cleaning, and replacement parts.',
            ),
            ServiceItem(
              id: 'svc_juicer_repair',
              appliance: a,
              title: 'Repair',
              blurb: 'Investigate leaks, drive faults, strainer fit or control problems.',
              pricePaise: 34900,
              durationMin: 45,
              included: const [
                'Troubleshoot drive, strainer fit, leaks, or control issues as applicable.',
                'Carry out the agreed repair and check operation.',
              ],
              notIncluded: 'Deep cleaning and blade sharpening. Replacement strainers, seals, and other parts.',
            ),
          ],
        Appliance.checkup => [
            ServiceItem(
              id: 'svc_all_appliance_checkup',
              appliance: a,
              title: 'All-appliance check up',
              blurb: 'Check eligible appliances in one visit and get a quote for recommended work.',
              pricePaise: 29900,
              durationMin: 90,
              mostBooked: true,
              included: const [
                'One visit to check the appliances you have across all Rasoi Care appliance categories, including refrigerators, dishwashers, and RO water purifiers.',
                'An explanation of the faults found and a quote for any recommended work.',
              ],
              notIncluded: 'Repairs, replacement parts, and consumables. Cleaning, installation, and follow-up visits.',
            ),
          ],
      };

  @override
  List<ServiceItem> catalog() {
    final items = <ServiceItem>[];
    for (final a in Appliance.values) {
      final services = servicesFor(a);
      if (services.isNotEmpty) items.add(services.first);
    }
    return items;
  }

  @override
  List<Issue> issuesFor(Appliance a) => switch (a) {
        Appliance.chimney => const [
            Issue('Weak or no suction', '', selected: true),
            Issue('Oil dripping from the hood', ''),
            Issue('Loud or rattling motor', ''),
            Issue('Auto-clean not working', ''),
            Issue('Lights not turning on', ''),
            Issue('Not switching on', ''),
          ],
        Appliance.hob => const [
            Issue('Burner won’t light', '', selected: true),
            Issue('Uneven flame', ''),
            Issue('Flame goes out', ''),
            Issue('Knob is stuck', ''),
            Issue('Needs cleaning', ''),
          ],
        Appliance.cooktop => const [
            Issue('Burner won’t light', '', selected: true),
            Issue('Uneven flame', ''),
            Issue('Flame goes out', ''),
            Issue('Knob is stuck', ''),
            Issue('Needs cleaning', ''),
          ],
        Appliance.microwave => const [
            Issue('Not heating', '', selected: true),
            Issue('Uneven heating', ''),
            Issue('Doesn’t switch on', ''),
            Issue('Door or latch issue', ''),
            Issue('Unusual noise', ''),
            Issue('Needs cleaning', ''),
          ],
        Appliance.mixerGrinder => const [
            Issue('Jar won’t turn', '', selected: true),
            Issue('Unusual noise', ''),
            Issue('Jar is leaking', ''),
            Issue('Speed control issue', ''),
            Issue('Doesn’t switch on', ''),
          ],
        Appliance.dishwasher => const [
            Issue('Dishes stay dirty', '', selected: true),
            Issue('Water won’t drain', ''),
            Issue('Water leaking', ''),
            Issue('Cycle stops early', ''),
            Issue('Doesn’t start', ''),
          ],
        Appliance.refrigerator => const [
            Issue('Not cooling', '', selected: true),
            Issue('Freezer issue', ''),
            Issue('Water leaking', ''),
            Issue('Unusual noise', ''),
            Issue('Door won’t seal', ''),
          ],
        Appliance.purifier => const [
            Issue('Low or no water flow', '', selected: true),
            Issue('Water tastes different', ''),
            Issue('Water leaking', ''),
            Issue('Filter warning', ''),
            Issue('Doesn’t switch on', ''),
          ],
        Appliance.airFryer => const [
            Issue('Not heating', '', selected: true),
            Issue('Uneven cooking', ''),
            Issue('Basket issue', ''),
            Issue('Unusual noise', ''),
            Issue('Doesn’t switch on', ''),
          ],
        Appliance.induction => const [
            Issue('Not heating', '', selected: true),
            Issue('Cookware not detected', ''),
            Issue('Error on display', ''),
            Issue('Controls don’t respond', ''),
            Issue('Doesn’t switch on', ''),
          ],
        Appliance.juicer => const [
            Issue('Juicer won’t turn', '', selected: true),
            Issue('Low juice output', ''),
            Issue('Unusual noise', ''),
            Issue('Juice is leaking', ''),
            Issue('Doesn’t switch on', ''),
          ],
        Appliance.checkup => const [
            Issue('Routine check of all appliances', '', selected: true),
            Issue('Something feels off but not sure what', ''),
            Issue('Moving into a new home', ''),
          ],
      };

  @override
  ApplianceDetail applianceDetail(Appliance a) => switch (a) {
        Appliance.chimney => const ApplianceDetail(
            heading: 'Chimney care',
            blurb: 'Get help with weak suction, oil buildup, noisy motors, or routine cleaning.',
          ),
        Appliance.hob => const ApplianceDetail(
            heading: 'Hob care',
            blurb: 'Book help with burner ignition, uneven flames, or everyday buildup.',
          ),
        Appliance.cooktop => const ApplianceDetail(
            heading: 'Cooktop care',
            blurb: 'Book cleaning or get help with burner and control issues.',
          ),
        Appliance.microwave => const ApplianceDetail(
            heading: 'Microwave & oven care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.mixerGrinder => const ApplianceDetail(
            heading: 'Mixer grinder care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.dishwasher => const ApplianceDetail(
            heading: 'Dishwasher care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.refrigerator => const ApplianceDetail(
            heading: 'Refrigerator care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.purifier => const ApplianceDetail(
            heading: 'RO purifier care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.airFryer => const ApplianceDetail(
            heading: 'Air fryer care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.induction => const ApplianceDetail(
            heading: 'Induction cooktop care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.juicer => const ApplianceDetail(
            heading: 'Juicer care',
            blurb: 'Choose the service that matches what your appliance needs.',
          ),
        Appliance.checkup => const ApplianceDetail(
            heading: 'All-appliance check up',
            blurb: 'One visit to check every appliance you have, with a quote for any recommended work.',
          ),
      };

  // No canned demo addresses — a real customer's saved addresses come from
  // their profile (the one collected at signup) and whatever they've picked
  // on the map during booking. See savedAddressesProvider in
  // lib/state/providers.dart, which is what screens actually watch.
  @override
  List<SavedAddress> addresses() => const [];

  // Purely a display list for the checkout "Pay with" selector — see
  // PaymentMethod's doc comment. "cod" reads "UPI to technician" only
  // (no cash), matching an earlier explicit request to drop cash as an
  // option once payment collection became visibly UPI-only.
  @override
  List<PaymentMethod> paymentMethods() => const [
        PaymentMethod('cod', 'Pay after the visit', 'UPI to technician', '₹',
            section: 'Pay on delivery'),
        PaymentMethod('upi_gpay', 'Google Pay', 'Pay by UPI', '▲', section: 'UPI apps'),
        PaymentMethod('upi_phonepe', 'PhonePe', 'Pay by UPI', '▲', section: 'UPI apps'),
        PaymentMethod('upi_paytm', 'Paytm', 'Pay by UPI', '▲', section: 'UPI apps'),
        PaymentMethod('card', 'Add a card', 'Credit or debit', '▭',
            section: 'Credit & debit cards'),
        PaymentMethod('netbank', 'Net banking', '12+ banks', '▤', section: 'More options'),
        PaymentMethod('wallet', 'Wallets', 'PhonePe, Amazon Pay & more', '◍',
            section: 'More options'),
      ];

  @override
  List<Booking> bookings({BookingStatus? status, bool completed = false}) {
    final all = <Booking>[
      Booking(
        id: 'CP-2481-NSK',
        title: 'Chimney deep clean',
        appliance: Appliance.chimney,
        status: BookingStatus.onTheWay,
        whenLabel: 'Today · 10:00–11:00 am · Home',
        addressLabel: 'Home',
        totalPaise: 80000,
        technician: _sandeep,
      ),
      const Booking(
        id: 'CP-2496-NSK',
        title: 'RO purifier — filter change',
        appliance: Appliance.purifier,
        status: BookingStatus.scheduled,
        whenLabel: '02 Aug · 4:00–6:00 pm · Parents',
        addressLabel: 'Parents',
        totalPaise: 129900,
      ),
      const Booking(
        id: 'CP-2109-NSK',
        title: 'Dishwasher — drain pump',
        appliance: Appliance.dishwasher,
        status: BookingStatus.completed,
        whenLabel: '12 Jun · Home',
        addressLabel: 'Home',
        totalPaise: 324000,
        stars: 5,
      ),
      const Booking(
        id: 'CP-1884-NSK',
        title: 'Chimney deep clean',
        appliance: Appliance.chimney,
        status: BookingStatus.completed,
        whenLabel: '12 Feb · Home',
        addressLabel: 'Home',
        totalPaise: 89900,
        stars: 5,
      ),
    ];
    if (completed) {
      return all.where((b) => b.status == BookingStatus.completed).toList();
    }
    return all
        .where((b) => b.status != BookingStatus.completed)
        .where((b) => status == null || b.status == status)
        .toList();
  }

  @override
  Booking? bookingById(String id) {
    for (final b in [...bookings(), ...bookings(completed: true)]) {
      if (b.id == id) return b;
    }
    return null;
  }

  @override
  Stream<int> etaStream(String bookingId) async* {
    var eta = 14;
    yield eta;
    while (eta > 0) {
      await Future<void>.delayed(const Duration(seconds: 4));
      eta -= 1;
      yield eta;
    }
  }

}
