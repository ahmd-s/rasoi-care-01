/// Indian vehicle registration numbers, kept in step with the server's
/// `normalize_vehicle_registration` (app.py) so the form and the API agree on
/// what is acceptable. Standard plates (MH31AB1234, DL1SAB1234) and the
/// Bharat series (22BH1234AA).
final _vehicleRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{1,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$');

/// Upper-cases and removes spaces/hyphens. Returns null when [input] is not a
/// plausible registration number — it never guesses or "repairs" a value.
String? normalizeVehicleRegistration(String? input) {
  if (input == null) return null;
  final cleaned = input.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();
  return _vehicleRe.hasMatch(cleaned) ? cleaned : null;
}

/// Display form with the usual grouping, e.g. MH31AB1234 -> "MH 31 AB 1234".
/// Falls back to the stored text when it doesn't match a known layout.
String formatVehicleRegistration(String stored) {
  final m = RegExp(r'^([A-Z]{2})([0-9]{1,2})([A-Z]{1,3})([0-9]{4})$')
      .firstMatch(stored);
  if (m != null) return '${m[1]} ${m[2]} ${m[3]} ${m[4]}';
  final bh = RegExp(r'^([0-9]{2})(BH)([0-9]{4})([A-Z]{1,2})$').firstMatch(stored);
  if (bh != null) return '${bh[1]} ${bh[2]} ${bh[3]} ${bh[4]}';
  return stored;
}
