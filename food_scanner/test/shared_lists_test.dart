import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/services/ingredient_filters.dart';
import 'package:food_scanner/services/list_templates.dart';
import 'package:food_scanner/services/shared_lists.dart';

void main() {
  test('list codes from typed text and QR codes', () {
    expect(SharedLists.codeFrom('k7p2qx'), 'K7P2QX');
    expect(SharedLists.codeFrom(' K7P-2QX '), 'K7P2QX');
    expect(SharedLists.codeFrom(SharedLists.qrData('ABC234')), 'ABC234');
    expect(SharedLists.codeFrom('0123456789012'), isNull); // a product barcode
    expect(SharedLists.codeFrom('abc'), isNull);
  });

  test('templates become normal lists', () {
    final d = IngredientFilters.defaults();
    for (final t in ListTemplates.all) {
      final f = t.toFilter(d);
      expect(f.name, t.name);
      expect(f.terms, isNotEmpty);
      expect(f.catchAll, isFalse);
    }
    final gluten = ListTemplates.all.firstWhere((t) => t.name == 'Gluten').toFilter(d);
    final withGluten = IngredientFilters.withList(d, gluten);
    expect(IngredientFilters.classifyAll('Enriched wheat flour', withGluten).map((m) => m.filter.name),
        contains('Gluten'));
  });
}
