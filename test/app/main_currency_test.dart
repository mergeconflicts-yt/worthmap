// Main currency (SPEC 4.4, 6.1): the stored choice and the region default.
import 'dart:io';

import 'package:contour/app/main_currency.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the device region picks the starting main currency', () {
    expect(defaultMainCurrency('en_US'), 'USD');
    expect(defaultMainCurrency('en_GB'), 'GBP');
    expect(defaultMainCurrency('ja_JP'), 'JPY');
    expect(defaultMainCurrency('en_IN'), 'INR');
    expect(defaultMainCurrency('zh_TW'), 'TWD');
    expect(defaultMainCurrency('de_DE'), 'EUR');
    expect(defaultMainCurrency('en_AU'), 'USD');
  });

  test('the store keeps a known code and ignores the rest', () async {
    final directory = await Directory.systemTemp.createTemp('contour-currency');
    addTearDown(() async {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    });
    final store = MainCurrencyStore.at(directory.path);

    expect(store.read(), isNull);
    await store.write('EUR');
    expect(store.read(), 'EUR');
    expect(MainCurrencyStore.at(directory.path).read(), 'EUR');

    await expectLater(store.write('XYZ'), throwsArgumentError);
    expect(store.read(), 'EUR');

    File('${directory.path}/main-currency').writeAsStringSync('not-a-code');
    expect(store.read(), isNull);
  });
}
