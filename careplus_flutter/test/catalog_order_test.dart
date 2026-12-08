import 'package:care_plus/data/mock_repository.dart';
import 'package:care_plus/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

// Prices follow the Maya Services price list (Dec 2026); the server's
// migrate_maya_price_list_2026_12 carries the same figures.
void main() {
  final repo = MockRepository();

  test('chimney starts with Steam deep cleaning (999) then Deep cleaning (1599)', () {
    final s = repo.servicesFor(Appliance.chimney);
    expect(s[0].id, 'svc_chimney_steam_deep_clean');
    expect(s[0].pricePaise, 99900);
    expect(s[1].id, 'svc_chimney_deep_clean_full');
    expect(s[1].pricePaise, 159900);
  });

  test('hob cleaning and repair prices', () {
    final s = repo.servicesFor(Appliance.hob);
    expect(s.firstWhere((x) => x.id == 'svc_hob_deep_clean_full').pricePaise, 79900);
    expect(s.firstWhere((x) => x.id == 'svc_hob_repair_visit').pricePaise, 59900);
  });

  test('small appliances: diagnosis 99, repair 349', () {
    for (final a in [Appliance.airFryer, Appliance.induction, Appliance.juicer]) {
      final s = repo.servicesFor(a);
      expect(s.map((x) => x.pricePaise), containsAll([9900, 34900]), reason: a.name);
    }
    expect(repo.servicesFor(Appliance.mixerGrinder).single.pricePaise, 34900);
  });
}
