// SPEC 6.9; SCREENS X70; DECISIONS `CLOSED-G10`, `CLOSE-STEPS`: the coverage
// read of a month close.
//
// Statements and values come from the recorded balance anchors: an anchor in
// the close month is that account's statement, and an account whose newest
// anchor is older than the month has a stale value. The open items need a read
// that does not exist yet, so they stay unknown and the step stays open
// (DECISIONS `CLOSE-OPEN-ITEMS`). Nothing here is invented.
library;

import '../core/dates.dart';
import '../data/repositories/accounts.dart';
import '../data/repositories/inbox.dart';
import '../domain/month_close/month_close.dart';

/// One account and its newest recorded anchor, for the close coverage.
final class CloseAccountRead {
  const CloseAccountRead({required this.name, this.newestAnchor});

  final String name;

  /// The newest recorded anchor date, or null when none exists.
  final LocalDate? newestAnchor;
}

/// The recorded coverage of one month.
final class CloseCoverage {
  const CloseCoverage({
    required this.month,
    required this.accounts,
    required this.inboxCount,
    required this.saved,
    this.skipped = const <CloseStepKind>{},
  });

  /// The first day of the month that is closed.
  final LocalDate month;
  final List<CloseAccountRead> accounts;

  /// The Inbox items that still need a check.
  final int inboxCount;

  /// True when a saved close revision exists for the month.
  final bool saved;
  final Set<CloseStepKind> skipped;

  /// The accounts with no anchor in the month.
  List<String> get statementsMissing => <String>[
        for (final account in accounts)
          if (account.newestAnchor == null ||
              account.newestAnchor!.compareTo(month) < 0)
            account.name,
      ];

  /// The accounts whose newest anchor is older than the month.
  List<String> get staleValues => <String>[
        for (final account in accounts)
          if (account.newestAnchor != null &&
              account.newestAnchor!.compareTo(month) < 0)
            account.name,
      ];
}

/// The close plan of [coverage].
///
/// Open items have no read yet, so both counts stay null and their step stays
/// open. The person can skip that step (`CLOSED-G10`).
MonthClosePlan planClose(CloseCoverage coverage) => planMonthClose(
      month: coverage.month,
      statementsMissing: coverage.statementsMissing,
      statementsTotal: coverage.accounts.length,
      inboxCount: coverage.inboxCount,
      staleValues: coverage.staleValues,
      openReimbursements: null,
      openTransfers: null,
      saved: coverage.saved,
      skipped: coverage.skipped,
    );

/// The close coverage read, or null when it is not available.
abstract interface class CloseCoverageGateway {
  Future<CloseCoverage?> load();
}

/// The release default until the vault composition supplies the read.
final class UnavailableCloseCoverageGateway implements CloseCoverageGateway {
  const UnavailableCloseCoverageGateway();

  @override
  Future<CloseCoverage?> load() async => null;
}

/// The vault-backed close coverage read.
final class SqlCloseCoverageGateway implements CloseCoverageGateway {
  SqlCloseCoverageGateway({
    required AccountRepository accounts,
    required InboxRepository inbox,
    required LocalDate Function() today,
    required LocalDate Function(LocalDate today) closeMonth,
  })  : _accounts = accounts,
        _inbox = inbox,
        _today = today,
        _closeMonth = closeMonth;

  final AccountRepository _accounts;
  final InboxRepository _inbox;
  final LocalDate Function() _today;
  final LocalDate Function(LocalDate today) _closeMonth;

  @override
  Future<CloseCoverage?> load() async {
    final today = _today();
    final month = _closeMonth(today);
    final reads = <CloseAccountRead>[];
    for (final account in await _accounts.list()) {
      final anchor = await _accounts.currentAnchor(account.id);
      reads.add(
        CloseAccountRead(
          name: account.name,
          newestAnchor: anchor == null ? null : LocalDate.parse(anchor.date),
        ),
      );
    }
    final page = await _inbox.page(limit: 100);
    return CloseCoverage(
      month: month,
      accounts: reads,
      inboxCount: page.rows.length,
      saved: false,
    );
  }
}
