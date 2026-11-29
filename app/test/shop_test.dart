import 'package:arac_teshis/services/shop.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kuruş Türk lirası biçiminde yazılır', () {
    expect(formatTl(89990), '899,90 TL');
    expect(formatTl(123456789), '1.234.567,89 TL');
    expect(formatTl(5), '0,05 TL');
  });

  test('sepet stok sınırını aşmaz ve isteği doğru kurar', () {
    final cart = Cart.instance..clear();
    const p = Product(id: 7, name: 'Adaptör', category: 'adaptor', priceKurus: 89990, stock: 2);
    cart.add(p);
    cart.add(p);
    cart.add(p); // stok 2
    expect(cart.qtyOf(7), 2);
    expect(cart.subtotalKurus, 179980);
    expect(cart.toRequest(), [
      {'id': 7, 'qty': 2}
    ]);
    cart.setQty(p, 0);
    expect(cart.isEmpty, true);
  });

  test('kargo bedava eşiği', () {
    const c = ShopCatalog([], 4990, 100000, true, false);
    expect(c.shippingFor(50000), 4990);
    expect(c.shippingFor(100000), 0);
    const noFree = ShopCatalog([], 4990, 0, true, false);
    expect(noFree.shippingFor(999999), 4990);
  });
}
