// X41d (SPEC 4.4; SCREENS X41d; flow F10): cash and bank.
//
// The cash you can use, the amount available until the next income, the
// expected balance of every cash account on one step chart, and the account
// rows. It writes nothing. Missing is never zero.
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/forecast/cash_forecast.dart';
import '../../l10n/generated/app_localizations.dart';
import 'cash_accounts_controller.dart';
import 'cash_flow_models.dart';

class X41dCashBank extends StatefulWidget {
  const X41dCashBank({
    required this.gateway,
    required this.onBack,
    this.onOpenCashFlow,
    this.onOpenCalendar,
    this.controller,
    super.key,
  });

  final CashFlowGateway gateway;
  final VoidCallback onBack;

  /// Opens X50b for one account (the lowest row).
  final ValueChanged<String>? onOpenCashFlow;

  /// Opens the calendar (the due row).
  final VoidCallback? onOpenCalendar;

  /// Test and golden seam: a prepared controller. The caller owns it.
  final CashAccountsController? controller;

  @override
  State<X41dCashBank> createState() => _X41dCashBankState();
}

class _X41dCashBankState extends State<X41dCashBank> {
  late final CashAccountsController _controller =
      widget.controller ?? CashAccountsController(gateway: widget.gateway);

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, _) {
        final view = _controller.view;
        return DetailScreen(
          header: ScreenHeader(
            leading: AppIconButton(
              icon: AppIcons.back,
              semanticLabel: l.paymentsBack,
              onPressed: widget.onBack,
            ),
            title: l.x41dTitle,
            dateLine: view == null ? null : l.x41dSubline(view.currencyCode),
          ),
          children: <Widget>[
            if (view == null)
              Text(
                _controller.status == CashAccountsStatus.loading
                    ? l.spendingLoading
                    : _controller.status == CashAccountsStatus.noAccount
                        ? l.x41dNoAccount
                        : l.x41dLoadFailed,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              )
            else
              ..._body(context, l, view),
          ],
        );
      },
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l,
    CashAccountsView view,
  ) {
    final cash = view.cashTotal;
    final due = view.dueTotal;
    final available = view.availableUntil;
    return <Widget>[
      ObHero(
        kicker: l.x41dKicker.toUpperCase(),
        value: cash == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.real(cash),
        variant: ObHeroVariant.detail,
        sideFigures: <HeroSideFigure>[
          HeroSideFigure(
            value: Text(
              '${view.accountCount}',
              style:
                  AppText.numberS.copyWith(color: context.tokens.textPrimary),
            ),
            period: l.x41dAccountsSide,
          ),
        ],
      ),
      GlassCard(
        variant: GlassCardVariant.list,
        child: SelectRow(
          name: l.x41dAvailableTitle(_day(view)),
          line: cash == null || due == null
              ? null
              : l.x41dAvailableLine(
                  _money(cash),
                  _money(due),
                  _day(view),
                ),
          chevron: false,
          stackValue: true,
          trailing: MoneyText(
            available == null
                ? ValueSpec.missing(l.wealthMissing)
                : ValueSpec.real(available),
            trimZeroFraction: true,
            style: AppText.numberXS,
          ),
        ),
      ),
      _chart(context, l, view),
      _facts(context, l, view),
      _accounts(context, l, view),
    ];
  }

  Widget _chart(
    BuildContext context,
    AppLocalizations l,
    CashAccountsView view,
  ) {
    final series = _alignedSeries(view);
    final lowest = view.lowest;
    final due = view.dueTotal;
    final title = lowest == null
        ? l.x41dChartEmpty
        : l.x41dChartSpoken(
            view.accountCount,
            _money(lowest.point.balance!),
            _dayOf(view, lowest.point),
            due == null ? l.wealthMissing : _money(due),
            view.nextIncomeDate == null ? l.x41dNextDays : _day(view),
          );
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x41dChartTitle,
      meta: view.nextIncomeDate == null ? l.x41dNextDays : _day(view),
      child: StepChart(
        title: title,
        series: series,
        emptyLabel: l.x41dChartEmpty,
      ),
    );
  }

  /// Every account on the same dates: today, each event day of any account and
  /// the horizon. A step holds its last balance, so an account without an
  /// event still shows its expected line to the end.
  List<StepSeries> _alignedSeries(CashAccountsView view) {
    final dates = <LocalDate>{view.today, view.horizonEnd};
    for (final account in view.accounts) {
      for (final point in account.forecast.points) {
        dates.add(point.date);
      }
    }
    final ordered = dates.toList()..sort();
    return <StepSeries>[
      for (var index = 0; index < view.accounts.length; index++)
        _alignedSeriesOf(view.accounts[index], ordered, index),
    ];
  }

  StepSeries _alignedSeriesOf(
    CashFlowView account,
    List<LocalDate> ordered,
    int index,
  ) {
    final eventDates = <LocalDate>{
      for (final point in account.forecast.points) point.date,
    };
    return StepSeries(
      name: account.accountName,
      mark: index == 0 ? ChartMark.neutral : ChartMark.inCash,
      points: <StepPoint>[
        for (final date in ordered)
          StepPoint(
            label: _short(date),
            amount: _balanceOn(account, date),
            hold: date != account.today &&
                date != account.horizonEnd &&
                !eventDates.contains(date),
          ),
      ],
    );
  }

  /// The expected balance of [account] at the end of [date].
  Money? _balanceOn(CashFlowView account, LocalDate date) {
    var balance = account.forecast.opening;
    for (final point in account.forecast.points) {
      if (point.date.compareTo(date) > 0) {
        break;
      }
      balance = point.balance;
    }
    return balance;
  }

  Widget _facts(
    BuildContext context,
    AppLocalizations l,
    CashAccountsView view,
  ) {
    final lowest = view.lowest;
    final due = view.dueTotal;
    final income = view.nextIncomeAmount;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x41dLowest,
            line: lowest == null
                ? null
                : l.x41dLowestLine(
                    lowest.account.accountName,
                    _short(lowest.point.date),
                  ),
            semanticLabel: l.x41dLowest,
            stackValue: true,
            onTap: lowest == null || widget.onOpenCashFlow == null
                ? null
                : () => widget.onOpenCashFlow!(lowest.account.accountId),
            trailing: MoneyText(
              lowest == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(lowest.point.balance!),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x41dDue(_day(view)),
            line: l.x41dDueLine(_paymentCount(view)),
            semanticLabel: l.x41dDue(_day(view)),
            stackValue: true,
            onTap: widget.onOpenCalendar,
            trailing: MoneyText(
              due == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(due),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (view.nextIncomeDate != null)
            SelectRow(
              name: l.x41dNextIncome,
              line: _short(view.nextIncomeDate!),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                income == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(income),
                sign: SignStyle.always,
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
        ],
      ),
    );
  }

  Widget _accounts(
    BuildContext context,
    AppLocalizations l,
    CashAccountsView view,
  ) {
    return GlassCard(
      title: l.x41dAccountsTitle,
      meta: '${view.accountCount}',
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          for (final account in view.accounts)
            SelectRow(
              name: account.accountName,
              line: _accountLine(l, account),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                account.forecast.opening == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(account.forecast.opening!),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
        ],
      ),
    );
  }

  String? _accountLine(AppLocalizations l, CashFlowView account) {
    final parts = <String>[
      if (account.payments.isNotEmpty)
        l.x41dPaymentsDue(account.payments.length),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  int _paymentCount(CashAccountsView view) {
    var count = 0;
    for (final account in view.accounts) {
      count += account.payments.length;
    }
    return count;
  }

  /// The date of the next income, or the end of the 30-day window.
  String _day(CashAccountsView view) =>
      _short(view.nextIncomeDate ?? view.horizonEnd);

  String _dayOf(CashAccountsView view, CashFlowPoint point) =>
      _short(point.date);

  String _short(LocalDate date) => formatDate(date, DateStyle.short);

  String _money(Money money) => formatValueState(
        ValueSpec.real(money),
        trimZeroFraction: true,
      ).text;
}
