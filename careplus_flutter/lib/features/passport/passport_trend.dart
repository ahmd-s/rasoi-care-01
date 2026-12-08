import '../../data/api/passport_client.dart';

/// Direction of an appliance's scored technician visits. Computed only from
/// the real visit history the server returned — never estimated.
enum PassportTrend { improving, declining, stable, baseline, none }

/// A change of fewer than this many points between the last two scored visits
/// is treated as "stable" rather than a real movement.
const passportTrendThreshold = 3;

PassportTrend passportTrendOf(PassportAppliance a) {
  final scored = [for (final v in a.history) if (v.score != null) v];
  if (scored.isEmpty) return PassportTrend.none;
  final dated = [for (final v in scored) if (v.date != null) v]
    ..sort((x, y) => y.date!.compareTo(x.date!)); // newest first
  // Without two dated, scored visits there is nothing to compare — say that a
  // baseline exists, never that something moved.
  if (dated.length < 2) return PassportTrend.baseline;
  final diff = dated[0].score! - dated[1].score!;
  if (diff >= passportTrendThreshold) return PassportTrend.improving;
  if (diff <= -passportTrendThreshold) return PassportTrend.declining;
  return PassportTrend.stable;
}

/// Appliances whose server-recommended next service falls within [days].
int appliancesDueWithin(KitchenPassport p, {int days = 30}) => p.appliances
    .where((a) => a.nextService != null && a.nextService!.estimatedDays <= days)
    .length;
