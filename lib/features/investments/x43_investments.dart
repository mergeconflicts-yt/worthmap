// X43 (SPEC 6.7, 4.5; SCREENS X43; flow F11): the investments hub.
//
// The value and its today's change, the period chips, the facts, the holdings
// list and the currency split. It writes nothing. A missing value, price or
// fact shows Missing, never zero. The period history, the bubbles view, the
// returns and the gain parts arrive with P4-15 to P4-17; the screen names what
// is not recorded yet instead of inventing it.
library;

import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'portfolio_models.dart';

class X43Investments extends StatefulWidget {
  const X43Investments({
    required this.gateway,
    required this.onBack,
    this.onOpenPrices,
    this.view,
    super.key,
  });

  final PortfolioGateway gateway;
  final VoidCallback onBack;

  /// Opens X89, the offline price state.
  final VoidCallback? onOpenPrices;

  /// Test and golden seam: a prepared view.
  final PortfolioView? view;

  @override
  State<X43Investments> createState() => _X43InvestmentsState();
}

enum _HoldingsView { bubbles, list, tree }

class _X43InvestmentsState extends State<X43Investments> {
  PortfolioView? _view;
  bool _loading = true;
  bool _failed = false;
  PortfolioPeriod _period = PortfolioPeriod.oneDay;
  _HoldingsView _holdingsView = _HoldingsView.bubbles;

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
        _failed = view == null;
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
        title: l.x43Title,
        dateLine: view == null ? null : _subline(l, view),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed || view == null)
          Text(
            l.x43Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, PortfolioView view) {
    return <Widget>[
      _hero(l, view),
      const VSpace(Space.m),
      _chips(l, view),
      const VSpace(Space.s),
      Text(
        l.x43ChangeCaption,
        style: AppText.caption.copyWith(color: context.tokens.textSecondary),
      ),
      const VSpace(Space.card),
      if (view.isEmpty)
        _empty(l)
      else ...<Widget>[
        _facts(l, view),
        const VSpace(Space.card),
        _holdings(l, view),
        if (view.currencies.isNotEmpty) ...<Widget>[
          const VSpace(Space.card),
          _currencies(l, view),
        ],
        const VSpace(Space.card),
        _regular(l, view),
        if (widget.onOpenPrices != null) ...<Widget>[
          const VSpace(Space.card),
          _pricesRow(l, view),
        ],
      ],
    ];
  }

  Widget _hero(AppLocalizations l, PortfolioView view) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    final change = view.changeFor(_period);
    final changeText = change == null
        ? l.wealthMissing
        : hidden
            ? formatValueState(
                ValueSpec.real(change.amount),
                hidden: true,
              ).text
            : formatMoney(
                wholeMoney(change.amount),
                sign: SignStyle.always,
                trimZeroFraction: true,
              );
    final tone = change == null
        ? HeroChangeTone.neutral
        : change.amount.isNegative
            ? HeroChangeTone.loss
            : HeroChangeTone.gain;
    final share = change == null
        ? null
        : change.amount.isNegative
            ? formatPercent(change.percent)
            : '+${formatPercent(change.percent)}';
    final hero = ObHero(
      value: view.value == null
          ? ValueSpec.missing(
              view.valueMissing ? l.wealthMissing : l.x43NoValue,
            )
          : ValueSpec.real(wholeMoney(view.value!)),
      variant: ObHeroVariant.detail,
      minFontSize: 28,
    );
    final side = HeroChange(amount: changeText, share: share, tone: tone);
    final chart = _period == PortfolioPeriod.oneDay ? _chart(l, view) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l.x43Kicker.toUpperCase(),
          style: AppText.labelCaps.copyWith(
            color: tokens.role(context.section).text,
          ),
          semanticsLabel: l.x43Kicker,
        ),
        const VSpace(Space.m),
        if (largeText) ...<Widget>[
          hero,
          const VSpace(Space.s),
          side,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Expanded(child: hero),
              const HSpace(Space.s),
              side,
            ],
          ),
        if (chart != null) ...<Widget>[
          const VSpace(Space.m),
          chart,
        ],
      ],
    );
  }

  /// SCREENS X43: the hero line for today's session. The demo seeds the
  /// session (`P4-DEMO-PORTFOLIO`); the release path has none until the app
  /// records a value history (`X43-PERIOD-HISTORY`), so the chart stays out.
  Widget? _chart(AppLocalizations l, PortfolioView view) {
    if (view.heroSeries.isEmpty) {
      return null;
    }
    final hidden = HiddenAmountsScope.resolve(context, null);
    return ExcludeSemantics(
      child: AreaLineChart(
        title: l.x43Kicker,
        tone: ChartTone.heroBackground,
        variant: LineChartVariant.hero,
        mark: ChartMark.invested,
        height: 148,
        hidden: hidden,
        points: <LinePoint>[
          for (final point in view.heroSeries)
            LinePoint(
              label: point.label,
              amount: point.amount == null ? null : wholeMoney(point.amount!),
            ),
        ],
      ),
    );
  }

  Widget _chips(AppLocalizations l, PortfolioView view) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return ChipRow(
      wrap: largeText,
      items: <ChipItem>[
        for (final period in PortfolioPeriod.values)
          ChipItem(
            label: _periodLabel(l, period),
            semanticLabel: _periodLabel(l, period),
            selected: period == _period,
            onPressed: () => setState(() => _period = period),
          ),
      ],
    );
  }

  Widget _facts(AppLocalizations l, PortfolioView view) {
    final hidden = HiddenAmountsScope.resolve(context, null);
    String amountText(Money? amount) {
      if (amount == null) {
        return l.wealthMissing;
      }
      return formatValueState(
        ValueSpec.real(wholeMoney(amount)),
        hidden: hidden,
        sign: SignStyle.always,
        trimZeroFraction: true,
      ).text;
    }

    FactStripTone tone(Money? amount) => amount == null
        ? FactStripTone.neutral
        : amount.isNegative
            ? FactStripTone.loss
            : FactStripTone.gain;
    final onCost = view.unrealisedPercent == null
        ? null
        : l.x43OnCost(formatPercent(view.unrealisedPercent!));
    return FactStrip(
      items: <FactStripItem>[
        FactStripItem(
          label: l.x43Unrealised,
          value: amountText(view.unrealised),
          meta: onCost,
          tone: tone(view.unrealised),
        ),
        FactStripItem(
          label: l.x43Realised,
          value: amountText(view.realisedThisYear),
          meta: view.year == null ? null : l.x43InYear('${view.year}'),
          tone: tone(view.realisedThisYear),
        ),
        FactStripItem(
          label: l.x43Largest,
          value: view.largestShare == null
              ? l.wealthMissing
              : formatPercent(view.largestShare!),
          meta: view.largestSymbol,
        ),
      ],
    );
  }

  Widget _holdings(AppLocalizations l, PortfolioView view) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    // A bubble pack of amounts is not shown where a list exists (DESIGN 6.1).
    final list = hidden || _holdingsView == _HoldingsView.list;
    return GlassCard(
      title: l.x43Holdings,
      meta: l.x43HoldingsCount(view.heldCount),
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          if (!hidden) ...<Widget>[
            ChipRow(
              items: <ChipItem>[
                ChipItem(
                  label: l.x43ViewBubbles,
                  semanticLabel: l.x43ViewBubbles,
                  selected: _holdingsView == _HoldingsView.bubbles,
                  onPressed: () =>
                      setState(() => _holdingsView = _HoldingsView.bubbles),
                ),
                ChipItem(
                  label: l.x43ViewList,
                  semanticLabel: l.x43ViewList,
                  selected: _holdingsView == _HoldingsView.list,
                  onPressed: () =>
                      setState(() => _holdingsView = _HoldingsView.list),
                ),
                ChipItem(
                  label: l.x43ViewTree,
                  semanticLabel: l.x43ViewTree,
                  selected: _holdingsView == _HoldingsView.tree,
                  onPressed: () =>
                      setState(() => _holdingsView = _HoldingsView.tree),
                ),
              ],
            ),
            const VSpace(Space.s),
          ],
          if (list) ...<Widget>[
            for (final holding in view.holdings)
              SelectRow(
                name: holding.symbol,
                line: holding.name,
                chevron: false,
                stackValue: true,
                trailing: _holdingValue(l, holding),
              ),
          ] else ...<Widget>[
            if (_holdingsView == _HoldingsView.bubbles)
              BubblePack(
                items: <BubbleItem>[
                  for (final holding in view.holdings)
                    if (holding.value != null)
                      BubbleItem(
                        key: holding.symbol,
                        label: holding.symbol,
                        valueMinor: holding.value!.minor,
                        changeMinor: holding.todayChange?.minor,
                      ),
                ],
                spokenLabel: _holdingsSpoken(l, view),
              )
            else
              Treemap(
                items: <TreemapItem>[
                  for (final holding in view.holdings)
                    if (holding.value != null)
                      TreemapItem(
                        key: holding.symbol,
                        label: holding.symbol,
                        valueMinor: holding.value!.minor,
                        changeMinor: holding.todayChange?.minor,
                      ),
                ],
                spokenLabel: _holdingsSpoken(l, view),
              ),
            const VSpace(Space.xs),
            Text(
              l.x43BubbleKey,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ],
          if (view.value == null)
            Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: Text(
                l.x43TotalMissing,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  /// One spoken label with every value the bubbles show (AGENTS 6.9).
  String _holdingsSpoken(AppLocalizations l, PortfolioView view) {
    final parts = <String>[
      for (final holding in view.holdings)
        if (holding.value != null)
          <String>[
            holding.symbol,
            formatMoney(wholeMoney(holding.value!), trimZeroFraction: true),
            if (holding.todayChange != null)
              formatMoney(
                wholeMoney(holding.todayChange!),
                sign: SignStyle.always,
                trimZeroFraction: true,
              )
            else
              l.wealthMissing,
          ].join(' '),
    ];
    return l.x43BubblesSpoken(parts.join('. '));
  }

  Widget _holdingValue(
    AppLocalizations l,
    PortfolioHoldingView holding,
  ) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    final value = holding.value;
    final change = holding.todayChange;
    final changeText = change == null
        ? (holding.assetClass == 'cash' ? l.x43NoReturn : l.wealthMissing)
        : formatValueState(
            ValueSpec.real(wholeMoney(change)),
            hidden: hidden,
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
        MoneyText(
          value == null
              ? ValueSpec.missing(l.wealthMissing)
              : ValueSpec.real(wholeMoney(value)),
          trimZeroFraction: true,
          style: AppText.numberXS,
        ),
        Text(changeText, style: AppText.caption.copyWith(color: colour)),
      ],
    );
  }

  Widget _currencies(AppLocalizations l, PortfolioView view) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    return GlassCard(
      title: l.x43ByCurrency,
      meta: l.x43InCurrency(view.mainCurrency.code),
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          for (final currency in view.currencies)
            SelectRow(
              name: currency.code,
              chevron: false,
              stackValue: true,
              trailing: Text(
                '${formatValueState(
                  ValueSpec.real(currency.value),
                  hidden: hidden,
                  trimZeroFraction: true,
                ).text}'
                ' · ${formatPercent(currency.share)}',
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  /// SCREENS X43: one row per repeating investment rule.
  Widget _regular(AppLocalizations l, PortfolioView view) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x43Regular,
      variant: GlassCardVariant.list,
      child: view.regularInvestments.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x46NoneRecorded,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            )
          : Column(
              children: <Widget>[
                for (final rule in view.regularInvestments)
                  SelectRow(
                    name: rule.name,
                    line: rule.date == null
                        ? l.x43NoDate
                        : formatDate(rule.date!, DateStyle.short),
                    chevron: false,
                    stackValue: true,
                    trailing: MoneyText(
                      rule.amountMinor == null
                          ? ValueSpec.missing(l.wealthMissing)
                          : ValueSpec.real(
                              wholeMoney(
                                Money.fromMinor(
                                  rule.amountMinor!,
                                  Currency.of(rule.currency),
                                ),
                              ),
                            ),
                      trimZeroFraction: true,
                      style: AppText.numberXS,
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _pricesRow(AppLocalizations l, PortfolioView view) {
    final date = view.priceDate;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43PricesRow,
        semanticLabel: l.x43PricesRow,
        onTap: widget.onOpenPrices,
        trailing: Text(
          date == null ? l.x43NoPrices : formatDate(date, DateStyle.short),
          style: AppText.body.copyWith(color: context.tokens.textSecondary),
        ),
      ),
    );
  }

  Widget _empty(AppLocalizations l) {
    final tokens = context.tokens;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l.x46NoneRecorded, style: AppText.bodyStrong),
          const VSpace(Space.xs),
          Text(
            l.x43NoneCaption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  String? _subline(AppLocalizations l, PortfolioView view) {
    final date = view.priceDate;
    if (date == null) {
      return l.x43NoPrices;
    }
    return l.x43Subline(
      formatDate(date, DateStyle.short),
      view.mainCurrency.code,
    );
  }

  String _periodLabel(AppLocalizations l, PortfolioPeriod period) =>
      switch (period) {
        PortfolioPeriod.oneDay => l.x43PeriodOneDay,
        PortfolioPeriod.oneMonth => l.x43PeriodOneMonth,
        PortfolioPeriod.oneYear => l.x43PeriodOneYear,
        PortfolioPeriod.all => l.x43PeriodAll,
      };
}
