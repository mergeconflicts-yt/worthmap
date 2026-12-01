// P4-18 (SPEC 4.4, 5.5; SCREENS X13): the main number on Home.
//
// The person chooses one of four numbers for the Home hero. The choice is a
// local preference in a small file next to the vault; it holds one enum name
// and no personal data (DECISIONS `P4-HOME-MAIN-NUMBER`).
library;

import 'dart:io';

/// SCREENS X13: the four choices, in reference order.
enum HomeMainNumber {
  availableUntil,
  netWorth,
  spentThisMonth,
  cash;

  /// The stored name. Unknown text is ignored on read.
  static HomeMainNumber? byName(String? name) {
    for (final value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }
}

/// The default (SCREENS X13: net worth is the default).
const HomeMainNumber defaultHomeMainNumber = HomeMainNumber.netWorth;

/// The chosen main number, in one small file beside the vault.
final class HomeMainNumberStore {
  HomeMainNumberStore._(this._file);

  final File _file;

  static HomeMainNumberStore at(String directory) =>
      HomeMainNumberStore._(File('$directory/home-main-number'));

  /// The stored choice, or null when absent or unreadable. Never a default.
  HomeMainNumber? read() {
    try {
      return HomeMainNumber.byName(_file.readAsStringSync().trim());
    } on Object {
      return null;
    }
  }

  Future<void> write(HomeMainNumber value) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString('${value.name}\n', flush: true);
  }
}
