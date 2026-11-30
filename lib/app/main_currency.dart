// Main currency (SPEC 4.4, 6.1; SCREENS X01).
//
// The person picks one main currency on the Welcome screen. It is stored in
// a small local file next to the vault, so the choice survives restarts. No
// network and no personal data in the file: only a three-letter code.
library;

import 'dart:io';

/// The v1 main currencies. The same set the account forms offer.
const List<String> mainCurrencies = <String>[
  'USD',
  'EUR',
  'GBP',
  'JPY',
  'INR',
  'TWD',
];

/// The device-region default. The euro area maps to EUR; any other region
/// uses USD until the person changes it.
String defaultMainCurrency(String localeName) {
  final parts = localeName.split(RegExp('[-_]'));
  final country = parts.isEmpty ? '' : parts.last.toUpperCase();
  return switch (country) {
    'US' => 'USD',
    'GB' => 'GBP',
    'JP' => 'JPY',
    'IN' => 'INR',
    'TW' => 'TWD',
    'AT' ||
    'BE' ||
    'CY' ||
    'DE' ||
    'EE' ||
    'ES' ||
    'FI' ||
    'FR' ||
    'GR' ||
    'IE' ||
    'IT' ||
    'LT' ||
    'LU' ||
    'LV' ||
    'MT' ||
    'NL' ||
    'PT' ||
    'SI' ||
    'SK' =>
      'EUR',
    _ => 'USD',
  };
}

/// The chosen main currency, in one small file.
final class MainCurrencyStore {
  MainCurrencyStore._(this._file);

  final File _file;

  /// Loads the store at [directory]. The file is read on each [read].
  static MainCurrencyStore at(String directory) =>
      MainCurrencyStore._(File('$directory/main-currency'));

  /// The stored code, or null when absent or unreadable. Never a default.
  String? read() {
    try {
      final code = _file.readAsStringSync().trim();
      return mainCurrencies.contains(code) ? code : null;
    } on Object {
      return null;
    }
  }

  /// Writes the choice. Only a known code is accepted.
  Future<void> write(String code) async {
    if (!mainCurrencies.contains(code)) {
      throw ArgumentError.value(code, 'code', 'Unknown main currency');
    }
    await _file.parent.create(recursive: true);
    await _file.writeAsString('$code\n', flush: true);
  }
}
