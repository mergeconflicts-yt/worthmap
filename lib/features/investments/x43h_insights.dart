// X43h (SPEC 4.5, 6.7; SCREENS X43h; flow F11): investment insights.
//
// Facts only, calculated on the phone: the two largest moves today, the
// largest holding, the currency split and effect, the money added each month,
// the lots, the fees and the corporate actions. It writes nothing and gives no
// advice. Missing is never zero (SPEC 4.3).

import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'insights_models.dart';

/// X43h: the recorded facts of the portfolio.
class X43hInsights extends StatefulWidget {
  const X43hInsights({
    required this.gateway,
    required this.onBack,
    this.view,
    super.key,
  });

  final InsightsGateway gateway;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared view.
  final InsightsView? view;

  @override
  State<X43hInsights> createState() => _X43hInsightsState();
}

class _X43hInsightsState extends State<X43hInsights> {
  InsightsView? _view;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.view != null) {
      _view = widget.view;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final view = await widget.gateway.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _view = view;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final view = _view;
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.x43hBack,
          onPressed: widget.onBack,
        ),
        title: l.x43hTitle,
        dateLine: l.x43hSubline,
      ),
      children: <Widget>[
        if (_loading)
          Text(l.x43hLoading, style: AppText.body)
        else if (view == null)
          Text(
            l.x43hUnavailable,
            style: AppText.body.copyWith(color: context.tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, InsightsView view) {
    return <Widget>[
      Text(
        l.x43hKicker.toUpperCase(),
        style: AppText.labelCaps.copyWith(
          color: context.tokens.role(context.section).text,
        ),
      ),
      const VSpace(Space.card),
      _today(l, view),
      const VSpace(Space.card),
      _currency(l, view),
      const VSpace(Space.card),
      _costs(l, view),
    ];
  }

  Widget _today(AppLocalizations l, InsightsView view) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x43hToday,
      variant: GlassCardVariant.list,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l.x43hTopMovers,
            style: AppText.captionStrong.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xs),
          if (view.movers.isEmpty)
            Text(
              l.x43hNoMovers,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            )
          else
            for (final mover in view.movers)
              SelectRow(
                name: mover.symbol,
                chevron: false,
                stackValue: true,
                trailing: Text(
                  mover.todayPercent == null
                      ? l.wealthMissing
                      : _signedPercent(mover.todayPercent!),
                  style: AppText.numberXS.copyWith(
                    color: mover.todayPercent == null ||
                            mover.todayPercent!.value.signum < 0
                        ? tokens.stateLoss
                        : tokens.stateGain,
                  ),
                ),
              ),
          const VSpace(Space.s),
          Text(
            l.x43hLargest,
            style: AppText.captionStrong.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xs),
          if (view.largestSymbol == null)
            Text(
              l.x46NoneRecorded,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            )
          else
            SelectRow(
              name: view.largestSymbol!,
              chevron: false,
              stackValue: true,
              trailing: Text(
                view.largestShare == null
                    ? l.wealthMissing
                    : l.x43hOfInvestments(
                        formatPercent(view.largestShare!),
                      ),
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _currency(AppLocalizations l, InsightsView view) {
    final tokens = context.tokens;
    final parts = <SplitBarPart>[
      for (var index = 0; index < view.currencies.length; index++)
        if (view.currencies[index].value case final value?)
          SplitBarPart(
            name: view.currencies[index].key,
            amount: value,
            mark: categoricalMark(index),
          ),
    ];
    return GlassCard(
      title: l.x43hCurrency,
      meta: view.currencies.length.toString(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (parts.isEmpty)
            Text(
              l.x46NoneRecorded,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            )
          else
            SplitBar(
              title: l.x43hCurrency,
              period: l.x43hSubline,
              parts: parts,
              columns: <String>[
                l.x43hColCurrency,
                l.x43hColValue,
                l.x43hColShare,
              ],
            ),
          const VSpace(Space.m),
          SelectRow(
            name: l.x43hEffect,
            line: view.effectCurrencies.isEmpty
                ? l.x43hEffectNone
                : l.x43hEffectMeta(view.effectCurrencies.join(', ')),
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.currencyEffect == null
                  ? l.wealthMissing
                  : _signed(view.currencyEffect!),
              style: AppText.numberXS.copyWith(
                color: view.currencyEffect == null ||
                        view.currencyEffect!.isNegative
                    ? tokens.stateLoss
                    : tokens.stateGain,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costs(AppLocalizations l, InsightsView view) {
    final tokens = context.tokens;
    final splitText = view.splitsThisYear == 0
        ? l.x43hNoSplits
        : view.splitsThisYear == 1
            ? l.x43hSplitOne
            : l.x43hSplits(view.splitsThisYear);
    Widget row(String name, String value, {String? line}) => SelectRow(
          name: name,
          line: line,
          chevron: false,
          stackValue: true,
          trailing: Text(
            value,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          ),
        );
    return GlassCard(
      title: l.x43hCosts,
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          row(
            l.x43hMoneyAdded,
            view.monthlyAdded == null
                ? l.wealthMissing
                : _whole(view.monthlyAdded!),
            line: view.monthlyNames.isEmpty
                ? null
                : l.x43hMoneyAddedMeta(view.monthlyNames.join(', ')),
          ),
          row(
            l.x43hCostBasis,
            l.x43hAverageCost,
            line: l.x43hLots(view.lots),
          ),
          row(
            l.x43hHoldingPeriods,
            l.x43hLots(view.lotsOverOneYear),
            line: l.x43hHeldOverLine,
          ),
          row(
            l.x43hFees,
            view.feesThisYear == null
                ? l.wealthMissing
                : _whole(view.feesThisYear!),
            line: l.x43hInYear(view.year.toString()),
          ),
          row(
            l.x43hCorporate,
            splitText,
            line: l.x43hInYear(view.year.toString()),
          ),
          row(l.x43hTarget, l.x43hNotSet),
        ],
      ),
    );
  }

  String _whole(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        trimZeroFraction: true,
      ).text;

  String _signed(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        sign: SignStyle.always,
        trimZeroFraction: true,
      ).text;

  String _signedPercent(Percent percent) {
    final text = formatPercent(percent);
    return percent.value.signum > 0 && !text.startsWith('+') ? '+$text' : text;
  }
}
