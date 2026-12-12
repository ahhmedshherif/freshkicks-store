import 'package:flutter_test/flutter_test.dart';
import 'package:freshkicks_store/catalog.dart';

void main() {
  test(
    'only the HTTPS storefront is trusted for in-app notification links',
    () {
      expect(
        isStore(Uri.parse('https://freshkicks-eg.com/product/shoes/')),
        isTrue,
      );
      expect(isStore(Uri.parse('https://www.freshkicks-eg.com/shop/')), isTrue);
      expect(
        isStore(Uri.parse('https://freshkicks-eg.com.example.com/')),
        isFalse,
      );
      expect(isStore(Uri.parse('https://freshkicks-eg.com:8443/')), isFalse);
      expect(isStore(Uri.parse('http://freshkicks-eg.com/')), isFalse);
    },
  );

  test('login links stay outside the guest journey', () {
    for (final path in ['/my-account/', '/wp-login.php', '/?mode=register']) {
      expect(isAccount(store.resolve(path)), isTrue);
    }
    expect(isAccount(store.resolve('/checkout/order-pay/')), isFalse);
  });
}
