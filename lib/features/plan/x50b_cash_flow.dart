// X50b (SPEC 4.8; SCREENS X50b; flow F14): the cash flow of one account.
//
// The lowest expected balance and its date, the step chart on event days only,
// the payments before the horizon and the caption that names the account. It
// writes nothing. Missing is never zero: a missing balance or amount leaves the
// later balances Missing.
library;

import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/forecast/cash_forecast.dart';
import '../../l10n/generated/app_localizations.dart';
import 'cash_flow_controller.dart';
import 'cash_flow_models.dart';

class X50bCashFlow extends StatefulWidget {
  const X50bCashFlow({
    required this.gateway,
    required this.onBack,
    this.accountId,
    this.controller,
    super.key,
  });

  final CashFlowGateway gateway;
  final VoidCallback onBack;

  /// The account to show; null takes the first cash account.
  final String? accountId;

  /// Test and golden seam: a prepared controller. The caller owns it.
  final CashFlowController? controller;

  @override
  State<X50bCashFlow> createState() => _X50bCashFlowState();
}

class _X50bCashFlowState extends State<X50bCashFlow> {
  late final CashFlowController _controller = widget.controller ??
      CashFlowController(
        gateway: widget.gateway,
        accountId: widget.accountId,
      );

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
            title: l.x50bTitle,
            dateLine: view == null
                ? null
                : l.x50bSubline(
                    view.accountName,
                    view.currencyCode,
                    formatDate(view.horizonEnd, DateStyle.short),
                  ),
          ),
          children: <Widget>[
            if (view == null)
              Text(
                _controller.status == CashFlowStatus.loading
                    ? l.spendingLoading
                    : _controller.status == CashFlowStatus.noAccount
                        ? l.x50bNoAccount
                        : l.x50bLoadFailed,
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
    CashFlowView view,
  ) {
    final currency = Currency.of(view.currencyCode);
    final lowest = view.forecast.lowest;
    return <Widget>[
      ObHero(
        kicker: l.x50bKicker(view.accountName).toUpperCase(),
        value: lowest == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.real(lowest.balance!),
        variant: ObHeroVariant.number,
        contextLine: lowest == null ? null : _heroLine(l, view, lowest),
      ),
      _chart(context, l, view, currency),
      _payments(context, l, view, currency),
    ];
  }

  Widget _chart(
    BuildContext context,
    AppLocalizations l,
    CashFlowView view,
    Currency currency,
  ) {
    final forecast = view.forecast;
    final points = <StepPoint>[
      StepPoint(
        label: formatDate(view.today, DateStyle.short),
        amount: forecast.opening,
      ),
      for (final point in forecast.points)
        StepPoint(
          label: formatDate(point.date, DateStyle.short),
          amount: point.balance,
        ),
    ];
    final lowest = forecast.lowest;
    final last = forecast.points.isEmpty
        ? forecast.opening
        : forecast.points.last.balance;
    final label = lowest == null || last == null
        ? l.x50bChartEmpty
        : l.x50bChartSpoken(
            view.accountName,
            forecast.opening == null
                ? l.wealthMissing
                : _money(forecast.opening!),
            _money(last),
            formatDate(view.horizonEnd, DateStyle.short),
            _money(lowest.balance!),
            formatDate(lowest.date, DateStyle.short),
          );
    return GlassCard(
      variant: GlassCardVariant.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          StepChart(
            title: label,
            series: <StepSeries>[
              StepSeries(name: view.accountName, points: points),
            ],
            emptyLabel: l.x50bChartEmpty,
          ),
          if (forecast.points.any((point) => point.estimated)) ...<Widget>[
            const VSpace(Space.xs),
            Text(
              l.wealthEstimated,
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _payments(
    BuildContext context,
    AppLocalizations l,
    CashFlowView view,
    Currency currency,
  ) {
    final tokens = context.tokens;
    final moneyOut = <Money>[
      for (final event in view.payments)
        if (event.amount != null) -event.amount!,
    ];
    final total = moneyOut.length == view.payments.length
        ? moneyOut.fold<Money>(
            Money.fromMinor(0, currency),
            (Money sum, Money amount) => sum + amount,
          )
        : null;
    return GlassCard(
      title: l.x50bPaymentsTitle(
        formatDate(view.horizonEnd, DateStyle.short),
      ),
      meta: l.x50bMeta(
        view.payments.length,
        total == null ? l.wealthMissing : _money(total),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final event in view.payments)
            SelectRow(
              name: event.name,
              line: _eventLine(l, event),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                event.amount == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(event.amount!),
                sign: SignStyle.always,
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          const VSpace(Space.s),
          Text(
            _caption(l, view),
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  String _caption(AppLocalizations l, CashFlowView view) {
    final base = l.x50bCaption(view.accountName);
    if (view.otherAccountEvents == 0) {
      return base;
    }
    return '$base ${l.x50bOtherEvents(view.otherAccountEvents)}';
  }

  String _heroLine(
    AppLocalizations l,
    CashFlowView view,
    CashFlowPoint lowest,
  ) {
    final day = formatDate(lowest.date, DateStyle.short);
    final income = view.nextIncomeDate;
    if (income == null) {
      return l.x50bHeroLineNoIncome(day);
    }
    return l.x50bHeroLine(day, formatDate(income, DateStyle.short));
  }

  String _eventLine(AppLocalizations l, CashEvent event) {
    final date = formatDate(event.date, DateStyle.short);
    final kind = _kindLabel(l, event.kind);
    final label = '$date · $kind';
    return event.estimated ? '${l.wealthEstimated} · $label' : label;
  }

  static String _kindLabel(AppLocalizations l, String? kind) => switch (kind) {
        'bill' => l.x50bKindBill,
        'subscription' => l.x50bKindSubscription,
        'premium' => l.x50bKindPremium,
        'emi' => l.x50bKindEmi,
        'tax' => l.x50bKindTax,
        'oneOff' => l.x50bKindOneOff,
        'investment' => l.x50bKindInvestment,
        _ => l.x50bKindPayment,
      };

  String _money(Money money) => formatValueState(
        ValueSpec.real(money),
        trimZeroFraction: true,
      ).text;
}
