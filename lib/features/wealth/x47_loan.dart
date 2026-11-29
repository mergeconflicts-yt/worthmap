// X47 (SPEC 6.6, 13.7, 13.16; SCREENS X47; flow F10): one loan.
//
// The amount left, the paid-off gauge, the debt facts, the next four payments
// from the exact amortisation schedule and the links. It writes nothing.
// Missing is never zero. A floating rate keeps one schedule: a reset date
// changes no stored EMI.
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/loans/loan_schedule.dart';
import '../../l10n/generated/app_localizations.dart';
import 'owe_models.dart';

/// How many future payments X47 lists.
const int kLoanNextPayments = 4;

class X47Loan extends StatefulWidget {
  const X47Loan({
    required this.gateway,
    required this.loanId,
    required this.today,
    required this.onBack,
    this.onOpenAccount,
    this.loan,
    super.key,
  });

  final OweGateway gateway;
  final String loanId;
  final LocalDate today;
  final VoidCallback onBack;

  /// Opens the paying account (X41).
  final ValueChanged<String>? onOpenAccount;

  /// Test and golden seam: a prepared loan.
  final LoanOwe? loan;

  @override
  State<X47Loan> createState() => _X47LoanState();
}

class _X47LoanState extends State<X47Loan> {
  LoanOwe? _loan;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loan = widget.loan;
    if (_loan != null) {
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final loan = await widget.gateway.loadLoan(widget.loanId);
      if (!mounted) {
        return;
      }
      setState(() {
        _loan = loan;
        _loading = false;
        _failed = loan == null;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final loan = _loan;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: loan?.name ?? l.x47Title,
        dateLine: loan?.institution,
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed || loan == null)
          Text(
            l.x47Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else
          ..._body(context, l, loan),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l,
    LoanOwe loan,
  ) {
    final currency = Currency.of(
      // The read carries no currency; the app composes one currency.
      _currencyCode,
    );
    final left = loan.leftMinor;
    final schedule = left == null
        ? const LoanSchedule(entries: <LoanScheduleEntry>[], clears: true)
        : buildLoanSchedule(
            balance: Money.fromMinor(left, currency),
            from: widget.today,
            emiDay: loan.emiDay,
            emi: Money.fromMinor(loan.emiMinor, currency),
            annualRate: Decimal.parse(loan.rateText),
          );
    return <Widget>[
      ObHero(
        kicker: l.x47Kicker(loan.name).toUpperCase(),
        value: left == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.real(Money.fromMinor(left, currency)),
        variant: ObHeroVariant.number,
        contextLine: _heroLine(l, loan, schedule, currency),
      ),
      _gauge(context, l, loan, currency),
      if (schedule.entries.isNotEmpty)
        _nextPayments(l, loan, schedule, currency),
      _links(context, l, loan, schedule),
    ];
  }

  Widget _gauge(
    BuildContext context,
    AppLocalizations l,
    LoanOwe loan,
    Currency currency,
  ) {
    final paidOff = loan.paidOffMinor;
    final share = loan.paidOffShare;
    return GlassCard(
      variant: GlassCardVariant.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: RingMeter(
              name: loan.name,
              value: Money.fromMinor(paidOff ?? 0, currency),
              limit: Money.fromMinor(loan.borrowedMinor, currency),
              mark: ChartMark.debt,
              paidLabel: l.x46PaidOff,
              leftLabel: l.x46Left,
            ),
          ),
          if (share != null) ...<Widget>[
            const VSpace(Space.xs),
            Center(
              child: Text(
                l.x46PaidOffShare(_percent(share)),
                style: AppText.caption.copyWith(
                  color: context.tokens.textSecondary,
                ),
              ),
            ),
          ],
          const VSpace(Space.m),
          SelectRow(
            name: l.x46Rate,
            line: loan.rateType == 'floating'
                ? l.x46RateFloating
                : l.x46RateFixed,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x46RateLine(_percentText(loan.rateText)),
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
          SelectRow(
            name: l.x47InterestPaid,
            line: l.x47InterestLine,
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.missing(l.wealthMissing),
              style: AppText.numberXS,
            ),
          ),
          if (loan.prepayment != null)
            SelectRow(
              name: l.x47Prepayment,
              line: l.x47PrepaymentLine,
              chevron: false,
              stackValue: true,
              trailing: Text(
                loan.prepayment!,
                style: AppText.body.copyWith(
                  color: context.tokens.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _nextPayments(
    AppLocalizations l,
    LoanOwe loan,
    LoanSchedule schedule,
    Currency currency,
  ) {
    final rows = schedule.entries.take(kLoanNextPayments).toList();
    final years = <String>{
      for (final row in rows) row.date.year.toString(),
    };
    return GlassCard(
      title: l.x47NextPayments,
      meta: l.x47NextMeta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final row in rows)
            SelectRow(
              name: years.length > 1 && row.date.year != widget.today.year
                  ? formatDate(row.date, DateStyle.monthYear)
                  : formatDate(row.date, DateStyle.short),
              line: l.x47NextLine(
                _money(row.principal, currency),
                _money(row.interest, currency),
              ),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(row.left),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          const VSpace(Space.s),
          Text(
            l.x47NextCaption,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _links(
    BuildContext context,
    AppLocalizations l,
    LoanOwe loan,
    LoanSchedule schedule,
  ) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          if (loan.payingAccountName != null)
            SelectRow(
              name: l.x47PaidFrom,
              line: loan.payingAccountName,
              semanticLabel: l.x47PaidFrom,
              stackValue: true,
              onTap:
                  loan.payingAccountId == null || widget.onOpenAccount == null
                      ? null
                      : () => widget.onOpenAccount!(loan.payingAccountId!),
            ),
          SelectRow(
            name: l.x47FullSchedule,
            line: l.x47FullScheduleLine(schedule.entries.length),
            chevron: false,
            stackValue: true,
          ),
        ],
      ),
    );
  }

  String? _heroLine(
    AppLocalizations l,
    LoanOwe loan,
    LoanSchedule schedule,
    Currency currency,
  ) {
    if (loan.leftMinor == null) {
      return null;
    }
    if (!schedule.clears) {
      return l.x47NoClearing;
    }
    final last = schedule.entries.isEmpty ? null : schedule.entries.last.date;
    return l.x47HeroLine(
      schedule.entries.length,
      _money(Money.fromMinor(loan.emiMinor, currency), currency),
      last == null ? l.wealthMissing : formatMonthYear(last),
    );
  }

  String _percent(Percent value) =>
      formatPercent(value, decimals: 1).replaceFirst('.0%', '%');

  String _percentText(String rateText) =>
      _percent(Percent.fromFraction(Decimal.parse(rateText)));

  String _money(Money money, Currency currency) => formatValueState(
        ValueSpec.real(money),
        trimZeroFraction: true,
      ).text;

  /// The app reads one main currency (SPEC 4.4).
  static const String _currencyCode = 'USD';
}
