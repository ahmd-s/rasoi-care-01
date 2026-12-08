import 'package:care_plus/data/mock_repository.dart';
import 'package:care_plus/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

// Prices follow carepoint-preview (Dec 2026); the server's
// migrate_preview_catalog_2026_12 holds the same base and type prices.
void main() {
  final repo = MockRepository();
  ServiceItem svc(Appliance a, String id) =>
      repo.servicesFor(a).firstWhere((s) => s.id == id);

  test('chimney prices depend on the chimney type', () {
    final filter = svc(Appliance.chimney, 'svc_chimney_filter_clean');
    expect(filter.priceFor('chimney-touch-panel'), 44900);
    expect(filter.priceFor('chimney-push-button'), 39900);
    expect(filter.priceFor('chimney-slanted'), 49900);
    final deep = svc(Appliance.chimney, 'svc_chimney_deep_clean_full');
    expect(deep.priceFor('chimney-touch-panel'), 134900);
    expect(deep.priceFor('chimney-push-button'), 129900); // base price
    expect(deep.priceFor('chimney-slanted'), 149900);
    expect(svc(Appliance.chimney, 'svc_chimney_steam_deep_clean').priceFor('chimney-push-button'), 69900);
    expect(svc(Appliance.chimney, 'svc_chimney_repair_visit').pricePaise, 19900);
  });

  test('steel cooktops are cheaper than glass-top', () {
    final clean = svc(Appliance.cooktop, 'svc_cooktop_deep_clean_full');
    expect(clean.priceFor('cooktop-steel-2-burner'), 34900);
    expect(clean.priceFor('cooktop-glass-2-burner'), 44900);
    expect(clean.forVariant('cooktop-steel-4-burner').pricePaise, 34900);
  });

  test('chimney has three types; refrigerator and RO are quote based', () {
    expect(Appliance.chimney.types.map((t) => t.label),
        ['Touch panel', 'Push button', 'Inclined decorative']);
    expect(repo.servicesFor(Appliance.refrigerator).single.quoteRequired, isTrue);
    expect(repo.servicesFor(Appliance.purifier).single.quoteRequired, isTrue);
    expect(repo.servicesFor(Appliance.checkup).single.pricePaise, 29900);
  });
}
