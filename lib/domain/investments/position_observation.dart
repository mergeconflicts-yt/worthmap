// SPEC 9.4; DATABASE_DESIGN 4.4; DECISIONS `CLOSED-G03`: position observations.
//
// An observation records what a statement or a broker screen showed on a date.
// It carries quantity or value only. It creates no purchase, no cost basis, no
// external flow and no realised gain, and a repeated observation from the same
// source is dropped so the same screenshot cannot add a second checkpoint
// (F12-A, F12-B).
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';

/// One recorded position checkpoint.
final class PositionObservation {
  const PositionObservation({
    required this.id,
    required this.accountId,
    required this.securityId,
    required this.date,
    required this.currency,
    this.quantity,
    this.value,
    this.sourceIdentityId,
  });

  final String id;
  final String accountId;
  final String securityId;
  final LocalDate date;
  final Currency currency;

  /// The shares seen, or null when the source showed only a value.
  final Decimal? quantity;

  /// The market value seen, or null when the source showed only a quantity.
  final Money? value;

  /// The source file or screenshot identity. A repeat of it is the same
  /// observation.
  final String? sourceIdentityId;
}

/// The observed position of one security at one date.
///
/// Its cost basis is always absent: an observation cannot invent cost
/// (F12-A). A value is Missing when the source showed only a quantity and no
/// price is known.
final class ObservedPosition {
  const ObservedPosition({
    required this.securityId,
    required this.date,
    required this.currency,
    this.quantity,
    this.value,
  });

  final String securityId;
  final LocalDate date;
  final Currency currency;
  final Decimal? quantity;
  final Money? value;
}

/// The observations that survive: one per source identity, keeping the first
/// one seen in the supplied order. An observation without a source identity is
/// always kept.
///
/// Throws [ArgumentError] for a mixed currency or a negative quantity.
List<PositionObservation> dedupeObservations(
  Iterable<PositionObservation> observations,
) {
  final seen = <String>{};
  final kept = <PositionObservation>[];
  for (final observation in observations) {
    final quantity = observation.quantity;
    if (quantity != null && quantity < Decimal.zero) {
      throw ArgumentError.value(
        quantity,
        'quantity',
        'Not negative',
      );
    }
    final value = observation.value;
    if (value != null && value.currency != observation.currency) {
      throw ArgumentError.value(
        value.currency.code,
        'value',
        'Must use the observation currency',
      );
    }
    final source = observation.sourceIdentityId;
    if (source != null && !seen.add(source)) {
      continue;
    }
    kept.add(observation);
  }
  return kept;
}

/// The latest observation per security, oldest first by date then first seen.
///
/// A later observation replaces an earlier one for the same security: what a
/// statement shows now is the current checkpoint.
List<PositionObservation> latestPerSecurity(
  Iterable<PositionObservation> observations,
) {
  final latest = <String, PositionObservation>{};
  for (final observation in observations) {
    final current = latest[observation.securityId];
    if (current == null || observation.date.compareTo(current.date) >= 0) {
      latest[observation.securityId] = observation;
    }
  }
  return latest.values.toList();
}

/// Turns observations into observed positions. The cost basis stays absent.
List<ObservedPosition> observedPositions(
  Iterable<PositionObservation> observations,
) =>
    <ObservedPosition>[
      for (final observation in latestPerSecurity(observations))
        ObservedPosition(
          securityId: observation.securityId,
          date: observation.date,
          currency: observation.currency,
          quantity: observation.quantity,
          value: observation.value,
        ),
    ];
