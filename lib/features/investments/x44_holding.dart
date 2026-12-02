// X44 (SPEC 4.5, 6.7; SCREENS X44; flow F11): holding detail.
//
// The hero, the period chips, the price line with the average-cost reference,
// the position facts, the ways the shares came in and the recorded lots. It
// writes nothing. A missing price, rate or fact shows Missing, never zero
// (SPEC 4.3). The chart has one spoken label and no table (CHART-NO-TABLE).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/investments/holding_detail.dart';
import '../../l10n/generated/app_localizations.dart';
import 'holding_detail_models.dart';

/// X44: the prepared holding, its periods and its lots.
class X44Holding extends StatefulWidget {
  const X44Holding({
    required this.gateway,
    required this.holdingId,
    required this.onBack,
    this.onAddEvent,
    this.view,
    super.key,
  });

  final HoldingDetailGateway gateway;
  final String holdingId;
  final VoidCallback onBack;

  /// Opens C04 with this holding's account and security
  /// (DECISIONS `C04-PRESET`).
  final void Function(String accountId, String securityId)? onAddEvent;

  /// Test and golden seam: a prepared view.
  final HoldingDetailView? view;

  @override
  State<X44Holding> createState() => _X44HoldingState();
}

class _X44HoldingState extends State<X44Holding> {
  HoldingPeriod _period = HoldingPeriod.oneYear;
  HoldingDetailView? _view;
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
    final view = await widget.gateway.load(widget.holdingId);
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
          semanticLabel: l.x44Back,
          onPressed: widget.onBack,
        ),
        title: view?.symbol,
        dateLine: view == null ? null : _subline(l, view),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.x44Loading, style: AppText.body)
        else if (view == null)
          Text(
            l.x44Unavailable,
            style: AppText.body.copyWith(color: context.tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, HoldingDetailView view) {
    return <Widget>[
      _hero(l, view),
      const VSpace(Space.m),
      _chips(l),
      const VSpace(Space.card),
      _chartCard(l, view),
      const VSpace(Space.card),
      _position(l, view),
      if (view.origins.rows.isNotEmpty) ...<Widget>[
        const VSpace(Space.card),
        _origins(l, view),
      ],
      if (view.lots.isNotEmpty) ...<Widget>[
        const VSpace(Space.card),
        _lots(l, view),
      ],
      const VSpace(Space.card),
      _facts(l, view),
      if (widget.onAddEvent != null) ...<Widget>[
        const VSpace(Space.card),
        _addEventRow(l, view),
      ],
      if (view.value == null) ...<Widget>[
        const VSpace(Space.s),
        Text(
          l.wealthMissing,
          style: AppText.caption.copyWith(
            color: context.tokens.textSecondary,
          ),
        ),
      ],
    ];
  }

  String _subline(AppLocalizations l, HoldingDetailView view) {
    final parts = <String>[
      view.name,
      if (view.exchange.isNotEmpty) view.exchange,
      view.currency.code,
    ];
    return parts.join(' · ');
  }

  Widget _hero(AppLocalizations l, HoldingDetailView view) {
    final tokens = context.tokens;
    final lines = <String>[
      if (view.price == null)
        l.x44NoPrice
      else
        l.x44PriceLine(
          formatMoney(Money.fromDecimal(view.price!, view.currency)),
        ),
      if (view.todayPercent != null)
        l.x44Today(_signedPercent(view.todayPercent!)),
      if (view.yearPercent != null)
        l.x44OneYear(_signedPercent(view.yearPercent!)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ObHero(
          kicker: l.x44Kicker(view.symbol, _shares(view.quantity)),
          value: view.value == null
              ? ValueSpec.missing(l.wealthMissing)
              : ValueSpec.real(wholeMoney(view.value!)),
          variant: ObHeroVariant.detail,
          minFontSize: 28,
          contextLine: lines.join(' · '),
          hiddenContextLine: lines.isEmpty ? null : lines.first,
        ),
        if (view.isEstimated) ...<Widget>[
          const VSpace(Space.xs),
          Text(
            l.x44Estimated,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ],
    );
  }

  Widget _chips(AppLocalizations l) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return ChipRow(
      wrap: largeText,
      items: <ChipItem>[
        for (final period in HoldingPeriod.values)
          ChipItem(
            label: _periodLabel(l, period),
            semanticLabel: _periodLabel(l, period),
            selected: period == _period,
            onPressed: () => setState(() => _period = period),
          ),
      ],
    );
  }

  Widget _chartCard(AppLocalizations l, HoldingDetailView view) {
    final tokens = context.tokens;
    final series = view.seriesFor(_period);
    final averageCost = view.averageCostMoney;
    final points = <LinePoint>[
      for (final point in series.points)
        LinePoint(
          label: formatDate(point.date, DateStyle.short),
          amount: point.price,
        ),
    ];
    // A lot sits at the first chart point on or after its date, inside the
    // period. Its dot keeps the lot's own price.
    final dates = <LocalDate>[for (final point in series.points) point.date];
    int? pointOf(LocalDate date) {
      if (dates.isEmpty ||
          date.compareTo(dates.first) < 0 ||
          date.compareTo(dates.last) > 0) {
        return null;
      }
      for (var i = 0; i < dates.length; i++) {
        if (dates[i].compareTo(date) >= 0) {
          return i;
        }
      }
      return null;
    }

    final marks = <LineMark>[
      for (final lot in view.lots)
        if (lot.price != null)
          if (pointOf(lot.date) case final index?)
            LineMark(
              index: index,
              amount: Money.fromDecimal(lot.price!, view.currency),
            ),
    ];
    return GlassCard(
      variant: GlassCardVariant.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AreaLineChart(
            title: l.x44ChartTitle(view.symbol),
            points: points,
            reference: averageCost == null
                ? null
                : LineReference(
                    amount: averageCost,
                    label: l.x44AverageCostLabel(formatMoney(averageCost)),
                  ),
            marks: marks,
            mark: ChartMark.section,
            emptyLabel: l.x44NoPriceHistory,
          ),
          const VSpace(Space.xs),
          Text(
            l.x44ChartCaption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _position(AppLocalizations l, HoldingDetailView view) {
    return GlassCard(
      title: l.x44Position,
      child: Column(
        children: <Widget>[
          FactStrip(
            items: <FactStripItem>[
              FactStripItem(
                label: l.x44Invested,
                value: _money(l, view.invested),
                meta: view.invested == null ? l.wealthMissing : null,
              ),
              FactStripItem(
                label: l.x44Unrealised,
                value: _money(l, view.unrealised),
                meta: view.unrealisedPercent == null
                    ? l.wealthMissing
                    : _signedPercent(view.unrealisedPercent!),
                tone: view.unrealised == null || view.unrealised!.isNegative
                    ? FactStripTone.neutral
                    : FactStripTone.gain,
              ),
              FactStripItem(
                label: l.x44Dividends,
                value: _money(l, view.dividends),
              ),
            ],
          ),
          const VSpace(Space.m),
          FactStrip(
            items: <FactStripItem>[
              FactStripItem(
                label: l.x44OfInvestments,
                value: _percent(l, view.ofInvestments),
              ),
              FactStripItem(
                label: l.x44OfNetWorth,
                value: _percent(l, view.ofNetWorth),
              ),
              FactStripItem(
                label: l.x44Realised,
                value: _money(l, view.realisedAllTime),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _origins(AppLocalizations l, HoldingDetailView view) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x44Origins,
      meta: l.x44OriginsMeta(_shares(view.origins.shares)),
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          for (final row in view.origins.rows)
            SelectRow(
              name: _originLabel(l, row.origin),
              chevron: false,
              stackValue: true,
              trailing: Text(
                '${_shares(row.shares)} · ${formatPercent(row.share, decimals: 0)}',
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _lots(AppLocalizations l, HoldingDetailView view) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x44Lots,
      meta: l.x44LotsMeta(view.lots.length),
      variant: GlassCardVariant.list,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final lot in view.lots)
            SelectRow(
              name: formatDate(lot.date, DateStyle.short),
              line: l.x44LotLine(
                _originLabel(l, lot.origin),
                _shares(lot.shares),
              ),
              chevron: false,
              stackValue: true,
              trailing: _lotTrailing(l, view, lot, tokens),
            ),
          const VSpace(Space.xs),
          Text(
            l.x44LotsCaption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _lotTrailing(
    AppLocalizations l,
    HoldingDetailView view,
    HoldingLot lot,
    ContourTokens tokens,
  ) {
    final price = lot.price;
    final priceText = price == null
        ? l.x44LotNoPrice
        : l.x44LotAtYear(
            formatMoney(Money.fromDecimal(price, view.currency)),
            lot.date.year.toString(),
          );
    Money? change;
    if (price != null && view.price != null) {
      change = Money.fromDecimal(
        (view.price! - price) * lot.shares,
        view.currency,
      );
    }
    final changeText = change == null
        ? l.wealthMissing
        : formatValueState(
            ValueSpec.real(change),
            sign: SignStyle.always,
            trimZeroFraction: true,
          ).text;
    final colour = change == null
        ? tokens.textSecondary
        : change.isNegative
            ? tokens.stateLoss
            : tokens.stateGain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          priceText,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
        Text(changeText, style: AppText.numberXS.copyWith(color: colour)),
      ],
    );
  }

  Widget _addEventRow(AppLocalizations l, HoldingDetailView view) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.c04RowName,
        line: l.c04RowLine,
        semanticLabel: '${l.c04RowName}. ${l.c04RowLine}',
        onTap: () => widget.onAddEvent!(view.accountId, view.securityId),
      ),
    );
  }

  Widget _facts(AppLocalizations l, HoldingDetailView view) {
    return GlassCard(
      title: l.x44Facts,
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x44Sector,
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.sector ?? l.x44NotRecorded,
              style: AppText.body.copyWith(color: context.tokens.textSecondary),
            ),
          ),
          SelectRow(
            name: l.x44Account,
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.accountName.isEmpty ? l.x44NotRecorded : view.accountName,
              style: AppText.body.copyWith(color: context.tokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  String _money(AppLocalizations l, Money? value) => value == null
      ? l.wealthMissing
      : formatValueState(
          ValueSpec.real(wholeMoney(value)),
          trimZeroFraction: true,
        ).text;

  String _percent(AppLocalizations l, Percent? value) =>
      value == null ? l.wealthMissing : formatPercent(value);

  String _signedPercent(Percent percent) {
    final text = formatPercent(percent);
    return percent.value > Decimal.zero && !text.startsWith('+')
        ? '+$text'
        : text;
  }

  String _shares(Object shares) {
    final text = shares.toString();
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  String _periodLabel(AppLocalizations l, HoldingPeriod period) =>
      switch (period) {
        HoldingPeriod.oneDay => l.x44PeriodOneDay,
        HoldingPeriod.oneWeek => l.x44PeriodOneWeek,
        HoldingPeriod.oneMonth => l.x44PeriodOneMonth,
        HoldingPeriod.yearToDate => l.x44PeriodYearToDate,
        HoldingPeriod.oneYear => l.x44PeriodOneYear,
        HoldingPeriod.all => l.x44PeriodAll,
      };

  String _originLabel(AppLocalizations l, HoldingOrigin origin) =>
      switch (origin) {
        HoldingOrigin.vest => l.x44OriginVest,
        HoldingOrigin.purchasePlan => l.x44OriginPlan,
        HoldingOrigin.bought => l.x44OriginBought,
        HoldingOrigin.transferred => l.x44OriginTransferred,
      };
}
