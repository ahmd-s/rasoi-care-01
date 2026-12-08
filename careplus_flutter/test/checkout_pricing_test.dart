import 'package:care_plus/data/mock_repository.dart';
import 'package:care_plus/data/models.dart';
import 'package:care_plus/state/providers.dart';
import 'package:flutter_test/flutter_test.dart';

// Same examples as the server's tests/test_variant_pricing.py.
void main() {
  final repo = MockRepository();
  ServiceItem svc(Appliance a, String id, [String? v]) =>
      repo.servicesFor(a).firstWhere((s) => s.id == id).forVariant(v);

  test('platform fee tiers', () {
    expect(platformFeeRupees(199), 38);
    expect(platformFeeRupees(200), 69);
    expect(platformFeeRupees(999), 69);
    expect(platformFeeRupees(1000), 89);
    expect(platformFeeRupees(0), 0);
  });

  test('touch-panel filter cleaning: 449 + 69 fee + 18% GST', () {
    final p = computePricing(
        [svc(Appliance.chimney, 'svc_chimney_filter_clean', 'chimney-touch-panel')],
        useCoins: false, coinsBalance: 0);
    expect(p.subtotalPaise, 44900);
    expect(p.platformFeePaise, 6900);
    expect(p.gstPaise, 9300); // 518 × 18% = 93.24 → 93
    expect(p.grandTotalPaise, 61100);
  });

  test('refrigerator request is quote based with no fee yet', () {
    final p = computePricing(
        [svc(Appliance.refrigerator, 'svc_fridge_service_request')],
        useCoins: false, coinsBalance: 0);
    expect(p.quoteRequired, isTrue);
    expect(p.grandTotalPaise, 0);
  });
}
