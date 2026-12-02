// X43g (SPEC 4.5, 13.12; SCREENS X43g; flow F11): Returns.
//
// One period control (1M · 1Y · 3Y · 5Y · All, default 1Y), the selected
// period's money-weighted return, and one table of both measures. Each metric
// is available or Missing on its own; a metric with no single result says "Not
// available". Missing is never 0% (SPEC 4.3). The screen writes nothing.
//
// The benchmark comparison and X43j wait for v1.1; the three terms are listed
// in the screen as words, with no link.
library;

import 'package:flutter/material.dart';

import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/returns/returns.dart';
import '../../l10n/generated/app_localizations.dart';
import 'returns_models.dart';
import 'x43j_glossary.dart';

/// X43g: the period chips, the hero return and the two-measure table.
class X43gReturns extends StatefulWidget {
  const X43gReturns({
    required this.gateway,
    required this.onBack,
    this.view,
    super.key,
  });

  final ReturnsGateway gateway;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared view.
  final ReturnsView? view;

  @override
  State<X43gReturns> createState() => _X43gReturnsState();
}

class _X43gReturnsState extends State<X43gReturns> {
  ReturnsView? _loaded;
  late ReturnsPeriod _period;
  bool _loading = false;

  ReturnsView get _view => widget.view ?? _loaded!;

  @override
  void initState() {
    super.initState();
    if (widget.view != null) {
      _loaded = widget.view;
      _period = widget.view!.selected;
    } else {
      _period = ReturnsPeriod.oneYear;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final view = await widget.gateway.load();
      if (mounted) {
        setState(() {
          _loaded = view;
          _period = view.selected;
          _loading = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_loaded == null && widget.view == null) {
      return DetailScreen(
        header: ScreenHeader(
          leading: AppIconButton(
            icon: AppIcons.back,
            semanticLabel: l.paymentsBack,
            onPressed: widget.onBack,
          ),
          title: l.x43gTitle,
          dateLine: l.x43gSubline,
        ),
        children: <Widget>[
          Text(
            _loading ? l.spendingLoading : l.spendingLoadFailed,
            style: AppText.caption,
          ),
        ],
      );
    }
    return DetailScreen(
      header: ScreenHeader(
        leading: AppIconButton(
          icon: AppIcons.back,
          semanticLabel: l.paymentsBack,
          onPressed: widget.onBack,
        ),
        title: l.x43gTitle,
        dateLine: l.x43gSubline,
      ),
      children: <Widget>[
        _hero(l),
        const VSpace(Space.m),
        _chips(l),
        const VSpace(Space.card),
        _table(l),
        if (_view.hasMissing) ...<Widget>[
          const VSpace(Space.s),
          Text(
            l.x43gMissingNote,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
        const VSpace(Space.card),
        _meaning(l),
      ],
    );
  }

  Widget _hero(AppLocalizations l) {
    final tokens = context.tokens;
    final result = _view.rowFor(_period).result;
    final value = result?.moneyWeighted;
    final basis =
        result != null && result.moneyWeightedBasis == MoneyWeightedBasis.xirr
            ? l.x43gBasisXirr
            : l.x43gBasisPeriod;
    final text = switch (value) {
      AvailableReturn(:final percent) => _signed(percent),
      MissingReturn() => l.wealthMissing,
      NotAvailableReturn() => l.x43gNotAvailable,
      null => l.wealthMissing,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l.x43gKicker(_spoken(l, _period)).toUpperCase(),
          style: AppText.labelCaps.copyWith(
            color: tokens.role(context.section).text,
          ),
        ),
        const VSpace(Space.m),
        Semantics(
          label: l.x43gHeroSpoken(text, basis),
          child: ExcludeSemantics(
            child: Text(
              text,
              style:
                  AppText.numberHeroLight.copyWith(color: tokens.textPrimary),
            ),
          ),
        ),
        const VSpace(Space.xs),
        Text(
          basis,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
      ],
    );
  }

  Widget _chips(AppLocalizations l) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return ChipRow(
      wrap: largeText,
      items: <ChipItem>[
        for (final period in ReturnsPeriod.values)
          ChipItem(
            label: _chip(l, period),
            semanticLabel: _spoken(l, period),
            selected: period == _period,
            onPressed: () => setState(() => _period = period),
          ),
      ],
    );
  }

  Widget _table(AppLocalizations l) {
    final tokens = context.tokens;
    final header = AppText.captionStrong.copyWith(color: tokens.textSecondary);
    final cell = AppText.bodyS.copyWith(color: tokens.textPrimary);
    final small = AppText.caption.copyWith(color: tokens.textSecondary);
    return GlassCard(
      title: l.x43gTableTitle,
      meta: l.x43gTableMeta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                flex: 2,
                child: Text(l.x43gColumnPeriod, style: header),
              ),
              Expanded(
                flex: 3,
                child: Text(l.x43gColumnYours, style: header),
              ),
              Expanded(
                flex: 3,
                child: Text(l.x43gColumnPortfolio, style: header),
              ),
            ],
          ),
          for (final period in ReturnsPeriod.values) ...<Widget>[
            const VSpace(Space.s),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: Text(_chip(l, period), style: cell),
                ),
                Expanded(
                  flex: 3,
                  child: _moneyWeightedCell(l, period, cell),
                ),
                Expanded(
                  flex: 3,
                  child: _portfolioCell(l, period, cell, small),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _moneyWeightedCell(
    AppLocalizations l,
    ReturnsPeriod period,
    TextStyle cell,
  ) {
    final result = _view.rowFor(period).result;
    final value = result?.moneyWeighted;
    if (value is AvailableReturn) {
      final text = result!.moneyWeightedBasis == MoneyWeightedBasis.xirr
          ? l.x43gPerYear(_signed(value.percent))
          : l.x43gForPeriod(_signed(value.percent));
      return Text(text, style: cell);
    }
    return _stateText(l, value, cell);
  }

  Widget _portfolioCell(
    AppLocalizations l,
    ReturnsPeriod period,
    TextStyle cell,
    TextStyle small,
  ) {
    final result = _view.rowFor(period).result;
    if (result == null) {
      return _stateText(l, null, cell);
    }
    final annualised = result.annualisedTwr;
    if (annualised is AvailableReturn) {
      final total = result.cumulativeTwr;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l.x43gPerYear(_signed(annualised.percent)), style: cell),
          if (total is AvailableReturn)
            Text(l.x43gTotal(_signed(total.percent)), style: small),
        ],
      );
    }
    final cumulative = result.cumulativeTwr;
    if (cumulative is AvailableReturn) {
      return Text(l.x43gTotal(_signed(cumulative.percent)), style: cell);
    }
    return _stateText(l, cumulative, cell);
  }

  Widget _stateText(AppLocalizations l, ReturnValue? value, TextStyle style) {
    final text =
        value is NotAvailableReturn ? l.x43gNotAvailable : l.wealthMissing;
    return Text(text, style: style);
  }

  Widget _meaning(AppLocalizations l) {
    final tokens = context.tokens;
    Widget term(String name, String text) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              name,
              style: AppText.bodyStrong.copyWith(color: tokens.textPrimary),
            ),
            Text(
              text,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      title: l.x43gMeaningTitle,
      onTap: () => showGlossarySheet(
        context,
        returns: _view.rowFor(_period),
      ),
      semanticLabel: '${l.x43gMeaningTitle}. ${l.x43jTitle}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          term(l.x43gMeaningXirrName, l.x43gMeaningXirr),
          term(l.x43gMeaningTwrName, l.x43gMeaningTwr),
          term(l.x43gMeaningCagrName, l.x43gMeaningCagr),
        ],
      ),
    );
  }

  String _signed(Percent percent) {
    final text = formatPercent(percent);
    return percent.value.signum < 0 ? text : '+$text';
  }

  String _chip(AppLocalizations l, ReturnsPeriod period) => switch (period) {
        ReturnsPeriod.oneMonth => l.x43gPeriodOneMonth,
        ReturnsPeriod.oneYear => l.x43gPeriodOneYear,
        ReturnsPeriod.threeYears => l.x43gPeriodThreeYears,
        ReturnsPeriod.fiveYears => l.x43gPeriodFiveYears,
        ReturnsPeriod.all => l.x43gPeriodAll,
      };

  String _spoken(AppLocalizations l, ReturnsPeriod period) => switch (period) {
        ReturnsPeriod.oneMonth => l.x43gPeriodOneMonthSpoken,
        ReturnsPeriod.oneYear => l.x43gPeriodOneYearSpoken,
        ReturnsPeriod.threeYears => l.x43gPeriodThreeYearsSpoken,
        ReturnsPeriod.fiveYears => l.x43gPeriodFiveYearsSpoken,
        ReturnsPeriod.all => l.x43gPeriodAllSpoken,
      };
}
