import 'package:ai_wardrobe_app/features/wardrobe/domain/wardrobe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('purchase prices preserve decimal amounts and round cost per wear', () {
    final price = PurchasePrice.parse('125.05', 'egp')!;
    expect(price.cents, 12505);
    expect(price.currency, 'EGP');
    expect(price.amount, '125.05');
    expect(price.perWear(2), 'EGP 62.53');
    expect(price.perWear(0), isNull);
    expect(PurchasePrice.parse('0', 'USD')!.perWear(3), 'USD 0.00');
    expect(PurchasePrice.parse('12.345', 'USD'), isNull);
    expect(PurchasePrice.parse('-2', 'USD'), isNull);
    expect(PurchasePrice.parse('2', ''), isNull);
  });
}
