// X50 / X50b: in-memory cash flow reads. It writes no database.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/forecast/cash_forecast.dart';
import 'package:contour/domain/periods/period_math.dart';
import 'package:contour/features/plan/cash_flow_models.dart';

/// A fixed cash flow view, or a read failure.
final class FakeCashFlowGateway implements CashFlowGateway {
  FakeCashFlowGateway({this.current, this.all, this.fail = false});

  final CashFlowView? current;
  final CashAccountsView? all;
  final bool fail;

  @override
  Future<CashFlowView?> load({String? accountId}) async {
    if (fail) {
      throw const CashFlowError(CashFlowErrorCode.loadFailed);
    }
    return current;
  }

  @override
  Future<CashAccountsView?> loadAll() async {
    if (fail) {
      throw const CashFlowError(CashFlowErrorCode.loadFailed);
    }
    if (all != null) {
      return all;
    }
    final view = current;
    if (view == null) {
      return null;
    }
    return CashAccountsView(
      currencyCode: view.currencyCode,
      today: view.today,
      horizonEnd: view.horizonEnd,
      nextIncomeDate: view.nextIncomeDate,
      accounts: <CashFlowView>[view],
      otherAccountEvents: view.otherAccountEvents,
    );
  }
}

Money _dollars(int whole) => Money.fromMinor(whole * 100, Currency.usd);

CashEvent _out(int month, int day, int whole, String name, String kind) =>
    CashEvent(
      date: LocalDate(2026, month, day),
      name: name,
      amount: _dollars(-whole),
      kind: kind,
    );

CashFlowView _build({
  required LocalDate from,
  required LocalDate to,
  required int opening,
  required List<CashEvent> events,
  required int others,
}) {
  final forecast = projectCashFlow(
    opening: _dollars(opening),
    events: events,
    from: from,
    to: to,
    currency: Currency.usd,
  );
  return CashFlowView(
    accountId: 'a',
    accountName: 'Checking',
    currencyCode: 'USD',
    today: from,
    horizonEnd: to,
    dueEnd: addDays(to, -1),
    forecast: forecast,
    payments: <CashEvent>[
      for (final event in events)
        if (event.amount!.isNegative) event,
    ],
    nextIncomeDate: to,
    otherAccountEvents: others,
  );
}

/// The Appendix A October window (SCREENS X50b).
CashFlowView cashFlowGoldenView() => _build(
      from: LocalDate(2026, 10, 13),
      to: LocalDate(2026, 11, 1),
      opening: 6450,
      others: 1,
      events: <CashEvent>[
        _out(10, 20, 45, 'Phone', 'bill'),
        _out(10, 22, 1240, 'Visa card', 'bill'),
        _out(10, 25, 500, 'VTI', 'investment'),
        _out(10, 28, 210, 'Health insurance', 'premium'),
        _out(10, 30, 420, 'Car loan', 'emi'),
        CashEvent(
          date: LocalDate(2026, 11, 1),
          name: 'Salary',
          amount: _dollars(8200),
          kind: 'income',
        ),
      ],
    );

/// The November window of the X50 calendar fixture, for its cash flow row.
CashFlowView cashFlowPlanRowView() => _build(
      from: LocalDate(2026, 11, 28),
      to: LocalDate(2026, 12, 1),
      opening: 6450,
      others: 0,
      events: <CashEvent>[
        _out(11, 30, 1800, 'Rent', 'bill'),
        CashEvent(
          date: LocalDate(2026, 12, 1),
          name: 'Salary',
          amount: _dollars(8200),
          kind: 'income',
        ),
      ],
    );

/// X41d: Checking and Savings with the Appendix A figures.
CashAccountsView cashAccountsGoldenView() {
  final checking = cashFlowGoldenView();
  final savings = _build(
    from: LocalDate(2026, 10, 13),
    to: LocalDate(2026, 11, 1),
    opening: 15000,
    others: 0,
    events: const <CashEvent>[],
  );
  return CashAccountsView(
    currencyCode: 'USD',
    today: LocalDate(2026, 10, 13),
    horizonEnd: LocalDate(2026, 11, 1),
    nextIncomeDate: LocalDate(2026, 11, 1),
    accounts: <CashFlowView>[
      checking,
      CashFlowView(
        accountId: 'b',
        accountName: 'Savings',
        currencyCode: 'USD',
        today: LocalDate(2026, 10, 13),
        horizonEnd: LocalDate(2026, 11, 1),
        dueEnd: LocalDate(2026, 10, 31),
        forecast: savings.forecast,
        payments: const <CashEvent>[],
        nextIncomeDate: LocalDate(2026, 11, 1),
      ),
    ],
    otherAccountEvents: 1,
  );
}
