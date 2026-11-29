// X46 (SPEC 6.6, 9.2; SCREENS X46; flow F10): What you owe.
//
// The owed total and its split, the debt facts, one loan gauge, the card
// statements and the empty other types. It writes nothing. Missing is never
// zero. The loan and card rows open X47 and X48 when those screens ship.
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'owe_models.dart';

class X46Owe extends StatefulWidget {
  const X46Owe({
    required this.gateway,
    required this.onBack,
    this.onOpenLoan,
    this.onOpenCard,
    this.onAdd,
    this.view,
    super.key,
  });

  final OweGateway gateway;
  final VoidCallback onBack;
  final ValueChanged<String>? onOpenLoan;
  final ValueChanged<String>? onOpenCard;

  /// Opens the Add chooser for the empty other type.
  final VoidCallback? onAdd;

  /// Test and golden seam: a prepared view.
  final OweView? view;

  @override
  State<X46Owe> createState() => _X46OweState();
}

class _X46OweState extends State<X46Owe> {
  OweView? _view;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _view = widget.view;
    if (_view != null) {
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
      final view = await widget.gateway.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _view = view;
        _loading = false;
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
    final view = _view;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: l.x46Title,
        dateLine: view == null ? null : l.x46Subline(view.currencyCode),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed) ...<Widget>[
          Text(
            l.wealthLoadFailed,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          ),
          AppButton(
            label: l.planRetry,
            variant: AppButtonVariant.soft,
            onPressed: _load,
          ),
        ] else if (view != null)
          ..._body(context, l, view),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    AppLocalizations l,
    OweView view,
  ) {
    final currency = Currency.of(view.currencyCode);
    return <Widget>[
      ObHero(
        kicker: l.x46Kicker.toUpperCase(),
        value: view.totalMinor == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.real(Money.fromMinor(view.totalMinor!, currency)),
        variant: ObHeroVariant.number,
      ),
      if (view.itemCount > 0) _split(context, l, view, currency),
      _facts(context, l, view, currency),
      if (view.loans.isNotEmpty) ...<Widget>[
        for (final loan in view.loans) _loan(context, l, loan, currency),
      ],
      if (view.cards.isNotEmpty) ...<Widget>[
        for (final card in view.cards) _card(context, l, card, currency),
      ],
      _other(context, l, view),
    ];
  }

  Widget _split(
    BuildContext context,
    AppLocalizations l,
    OweView view,
    Currency currency,
  ) {
    final parts = <SplitBarPart>[
      for (final loan in view.loans)
        SplitBarPart(
          name: loan.name,
          amount: Money.fromMinor(loan.leftMinor ?? 0, currency),
          mark: ChartMark.debt,
        ),
      for (final card in view.cards)
        SplitBarPart(
          name: card.name,
          amount: Money.fromMinor(card.balanceMinor ?? 0, currency),
          mark: ChartMark.debt,
        ),
    ];
    return GlassCard(
      variant: GlassCardVariant.stage,
      child: SplitBar(
        title: l.x46Title,
        period: formatDate(view.today, DateStyle.monthYear),
        parts: parts,
        columns: <String>[
          l.x46ColumnItem,
          l.x46ColumnAmount,
          l.x46ColumnShare,
        ],
      ),
    );
  }

  Widget _facts(
    BuildContext context,
    AppLocalizations l,
    OweView view,
    Currency currency,
  ) {
    final payments = view.paymentsPerMonthMinor;
    final moneyIn = view.moneyInMonthMinor;
    final share = payments == null || moneyIn == null || moneyIn <= 0
        ? null
        : Percent.fromFraction(
            (Decimal.fromInt(payments) / Decimal.fromInt(moneyIn))
                .toDecimal(scaleOnInfinitePrecision: 6),
          );
    final fees = view.feesYearMinor;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x46PaymentsMonth,
            line: share == null ? null : l.x46OfMoneyIn(_percentWhole(share)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              payments == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(Money.fromMinor(payments, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x46InterestFees,
            line: fees == null
                ? null
                : l.x46FeesLine('${view.today.year}', _money(fees, currency)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.missing(l.wealthMissing),
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x46Items,
            line: null,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x46ItemCount(view.loans.length, view.cards.length),
              textAlign: TextAlign.end,
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loan(
    BuildContext context,
    AppLocalizations l,
    LoanOwe loan,
    Currency currency,
  ) {
    final paidOff = loan.paidOffMinor;
    final share = loan.paidOffShare;
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x46LoansTitle,
      meta: '1',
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
            name: l.x46Left,
            line: l.x46Emis(_money(loan.emiMinor, currency), loan.emiDay),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              loan.leftMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(Money.fromMinor(loan.leftMinor!, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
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
          if (loan.endDate != null)
            SelectRow(
              name: l.x46LastEmi,
              line: l.x46EmiDay(loan.emiDay),
              chevron: false,
              stackValue: true,
              trailing: Text(
                formatDate(loan.endDate!, DateStyle.monthYear),
                style: AppText.body.copyWith(
                  color: context.tokens.textSecondary,
                ),
              ),
            ),
          SelectRow(
            name: loan.name,
            line: loan.institution,
            semanticLabel: loan.name,
            stackValue: true,
            onTap: widget.onOpenLoan == null
                ? null
                : () => widget.onOpenLoan!(loan.id),
            trailing: MoneyText(
              loan.leftMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(Money.fromMinor(loan.leftMinor!, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    AppLocalizations l,
    CardOwe card,
    Currency currency,
  ) {
    final limit = card.limitMinor;
    final full = card.fullAmountMinor;
    final share = card.limitUsedShare;
    return GlassCard(
      title: l.x46CardsTitle,
      meta: '1',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectRow(
            name: l.x46FullAmount,
            line: card.dueDate == null
                ? null
                : l.x46DueOn(formatDate(card.dueDate!, DateStyle.short)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              full == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(Money.fromMinor(full, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x46Minimum,
            line: card.dueDate == null
                ? null
                : l.x46DueOn(formatDate(card.dueDate!, DateStyle.short)),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              card.minimumMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(
                      Money.fromMinor(card.minimumMinor!, currency),
                    ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (card.payingAccountName != null)
            SelectRow(
              name: l.x46AfterPayment(card.payingAccountName!),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                card.payingAccountAfterMinor == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(
                        Money.fromMinor(
                          card.payingAccountAfterMinor!,
                          currency,
                        ),
                      ),
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          if (limit != null && full != null) ...<Widget>[
            const VSpace(Space.s),
            CapsuleMeter(
              value: full,
              limit: limit,
              spokenLabel: l.x46LimitSpoken(
                _money(full, currency),
                _money(limit, currency),
                share == null ? l.wealthMissing : _percentWhole(share),
              ),
            ),
            const VSpace(Space.xs),
            Text(
              l.x46LimitLine(
                _money(full, currency),
                _money(limit, currency),
                share == null ? l.wealthMissing : _percentWhole(share),
              ),
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
          const VSpace(Space.s),
          SelectRow(
            name: card.name,
            line: _cardLine(l, card, currency),
            semanticLabel: card.name,
            stackValue: true,
            onTap: widget.onOpenCard == null
                ? null
                : () => widget.onOpenCard!(card.id),
            trailing: MoneyText(
              card.balanceMinor == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(
                      Money.fromMinor(card.balanceMinor!, currency),
                    ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
        ],
      ),
    );
  }

  Widget _other(
    BuildContext context,
    AppLocalizations l,
    OweView view,
  ) {
    return GlassCard(
      title: l.x46OtherTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final name in view.otherNames)
            SelectRow(
              name: name,
              chevron: false,
              stackValue: true,
            ),
          if (view.otherCount == 0) ...<Widget>[
            SelectRow(
              name: l.x46OtherType,
              line: l.x46NoneRecorded,
              semanticLabel: '${l.x46OtherType}. ${l.x46NoneRecorded}',
              onTap: widget.onAdd,
              chevron: false,
            ),
            const VSpace(Space.xs),
            Text(
              l.x46NoneCaption,
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String? _cardLine(
    AppLocalizations l,
    CardOwe card,
    Currency currency,
  ) {
    final fee = card.annualFeeMinor;
    final feeDate = card.annualFeeDate;
    if (fee == null || feeDate == null) {
      return card.institution;
    }
    return l.x46AnnualFee(
      _money(fee, currency),
      formatDate(feeDate, DateStyle.short),
    );
  }

  String _percent(Percent value) =>
      formatPercent(value, decimals: 1).replaceFirst('.0%', '%');

  /// A whole percent, for a share of another amount ("20% of money in").
  String _percentWhole(Percent value) => formatPercent(value, decimals: 0);

  /// A stored rate fraction as a percent (0.07 is 7%).
  String _percentText(String rateText) => _percent(
        Percent.fromFraction(Decimal.parse(rateText)),
      );

  String _money(int minor, Currency currency) => formatValueState(
        ValueSpec.real(Money.fromMinor(minor, currency)),
        trimZeroFraction: true,
      ).text;
}
