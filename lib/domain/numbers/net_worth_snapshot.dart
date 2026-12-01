// SPEC 4.7; NUM-001: one net worth snapshot at a date.
//
// Pure data: every account and holding with its native value, quantity, price
// and rate at the date, or Missing. The app read fills it; the bridge parts use
// it. No formatting and no data imports (AGENTS 6.3).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';

/// The kind of one net worth item.
enum SnapshotItemKind { cash, valued, investment, loan, card }

/// One item at a snapshot date.
final class SnapshotItem {
  const SnapshotItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    this.quantity,
    this.price,
    this.rateToMain,
    this.nativeMinor,
    this.mainMinor,
  });

  final String id;
  final String name;
  final SnapshotItemKind kind;
  final String currencyCode;

  /// The shares held, for an investment item.
  final Decimal? quantity;

  /// The local price per share, for an investment item.
  final Decimal? price;

  /// Main units per one unit of [currencyCode]. Null for the main currency and
  /// for a missing pair.
  final Decimal? rateToMain;

  /// The value in [currencyCode], or null when Missing.
  final int? nativeMinor;

  /// The value in the main currency, or null when Missing.
  final int? mainMinor;

  bool get isLiability =>
      kind == SnapshotItemKind.loan || kind == SnapshotItemKind.card;

  bool get isMissing => mainMinor == null;
}

/// One net worth snapshot.
final class NetWorthSnapshot {
  const NetWorthSnapshot({
    required this.date,
    required this.mainCurrency,
    required this.items,
  });

  final LocalDate date;
  final Currency mainCurrency;
  final List<SnapshotItem> items;

  /// Every item is valued.
  bool get isComplete => items.every((item) => !item.isMissing);

  /// The net worth, or null when an item is Missing.
  int? get totalMinor {
    var sum = 0;
    for (final item in items) {
      final value = item.mainMinor;
      if (value == null) {
        return null;
      }
      sum += value;
    }
    return sum;
  }

  /// What you own, or null when an item is Missing.
  int? get assetsMinor {
    var sum = 0;
    for (final item in items) {
      if (item.isLiability) {
        continue;
      }
      final value = item.mainMinor;
      if (value == null) {
        return null;
      }
      sum += value;
    }
    return sum;
  }

  /// What you owe, as a positive magnitude, or null when Missing.
  int? get liabilitiesMinor {
    var sum = 0;
    for (final item in items) {
      if (!item.isLiability) {
        continue;
      }
      final value = item.mainMinor;
      if (value == null) {
        return null;
      }
      sum += value;
    }
    return -sum;
  }
}
