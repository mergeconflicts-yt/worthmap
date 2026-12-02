// C04 (SPEC 6.7, 9.4; DECISIONS `C04-SCOPE`): the manual event form data port.
//
// The form reads one option set and the shares held on a date, and it writes
// one event. Nothing here formats a number or builds a word.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../domain/investments/event_draft.dart';

/// One account choice.
final class EventAccount {
  const EventAccount({
    required this.id,
    required this.name,
    required this.currencyCode,
  });

  final String id;
  final String name;
  final String currencyCode;
}

/// One security choice. The symbol names the row; the line gives the market.
final class EventSecurity {
  const EventSecurity({
    required this.id,
    required this.symbol,
    required this.name,
    required this.exchange,
    required this.currencyCode,
  });

  final String id;
  final String symbol;
  final String name;
  final String exchange;
  final String currencyCode;
}

/// Everything the form needs before the person types.
final class EventOptions {
  const EventOptions({
    required this.accounts,
    required this.securities,
    required this.today,
  });

  final List<EventAccount> accounts;
  final List<EventSecurity> securities;
  final LocalDate today;
}

/// The C04 data port.
abstract interface class InvestmentEventGateway {
  Future<EventOptions> loadOptions();

  /// The shares held on [date], before this event. A missing holding is zero.
  Future<Decimal> heldQuantity({
    required String accountId,
    required String securityId,
    required LocalDate date,
  });

  /// Writes one event and its cash posting in one command. A repeated save of
  /// the same draft returns the first result.
  Future<void> save(InvestmentEventDraft draft);
}

/// Safe failure codes (no amount, name or id in the text).
enum EventErrorCode { notWired, loadFailed, saveFailed }

class EventError implements Exception {
  const EventError(this.code);

  final EventErrorCode code;

  @override
  String toString() => 'EventError(${code.name})';
}

/// The placeholder before the vault is mounted. It writes nothing.
final class UnavailableEventGateway implements InvestmentEventGateway {
  const UnavailableEventGateway();

  @override
  Future<EventOptions> loadOptions() async => EventOptions(
        accounts: const <EventAccount>[],
        securities: const <EventSecurity>[],
        today: LocalDate(2026, 1, 1),
      );

  @override
  Future<Decimal> heldQuantity({
    required String accountId,
    required String securityId,
    required LocalDate date,
  }) async =>
      Decimal.zero;

  @override
  Future<void> save(InvestmentEventDraft draft) async =>
      throw const EventError(EventErrorCode.notWired);
}
