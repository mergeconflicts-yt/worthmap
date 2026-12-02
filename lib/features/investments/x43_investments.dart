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
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'portfolio_models.dart';

class X43Investments extends StatefulWidget {
  const X43Investments({
    required this.gateway,
    required this.onBack,
    this.onOpenPrices,
    this.onReturns,
    this.onOpenHolding,
    this.onOpenAllocation,
    this.onOpenGains,
    this.onOpenDividends,
    this.onOpenInsights,
    this.onAddEvent,
    this.view,
    super.key,
  });

  final PortfolioGateway gateway;
  final VoidCallback onBack;

  /// Opens X89, the offline price state.
  final VoidCallback? onOpenPrices;

  /// Opens X43g, the returns screen.
  final VoidCallback? onReturns;

  /// Opens X44 for one holding.
  final ValueChanged<String>? onOpenHolding;

  /// Opens X43b, the allocation screen.
  final VoidCallback? onOpenAllocation;

  /// Opens X43e, the gains screen.
  final VoidCallback? onOpenGains;

  /// Opens X43f, the dividends screen.
  final VoidCallback? onOpenDividends;

  /// Opens X43h, the insights screen.
  final VoidCallback? onOpenInsights;

  /// Opens C04, the recorded-event form (DECISIONS `C04-SCOPE`).
  final VoidCallback? onAddEvent;

  /// Test and golden seam: a prepared view.
  final PortfolioView? view;

  @override
  State<X43Investments> createState() => _X43InvestmentsState();
}

enum _HoldingsView { bubbles, list, tree }

const String _allAccountsKey = '__all_accounts__';
const String _allAssetsKey = '__all_assets__';

final List<({String key, String Function(AppLocalizations) label})>
    _assetClasses = <({String key, String Function(AppLocalizations) label})>[
  (key: 'equityEtfs', label: (l) => l.x43FilterEquityEtfs),
  (key: 'stocks', label: (l) => l.x43FilterStocks),
  (key: 'bonds', label: (l) => l.x43FilterBonds),
  (key: 'mutualFunds', label: (l) => l.x43FilterMutualFunds),
  (key: 'cash', label: (l) => l.x43CashLabel),
  (key: 'gold', label: (l) => l.x43FilterGold),
];

class _X43InvestmentsState extends State<X43Investments> {
  PortfolioView? _view;
  bool _loading = true;
  bool _failed = false;
  PortfolioPeriod _period = PortfolioPeriod.oneDay;
  _HoldingsView _holdingsView = _HoldingsView.bubbles;
  PortfolioHoldingFilter _filter = const PortfolioHoldingFilter();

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
        if (widget.onOpenGains != null) ...<Widget>[
          const VSpace(Space.card),
          _gainsRow(l),
        ],
        if (widget.onOpenDividends != null) ...<Widget>[
          const VSpace(Space.card),
          _dividendsRow(l),
        ],
        if (widget.onOpenInsights != null) ...<Widget>[
          const VSpace(Space.card),
          _insightsRow(l),
        ],
        if (widget.onOpenAllocation != null) ...<Widget>[
          const VSpace(Space.card),
          _allocationRow(l),
        ],
        if (widget.onReturns != null) ...<Widget>[
          const VSpace(Space.card),
          _returnsRow(l),
        ],
        if (widget.onAddEvent != null) ...<Widget>[
          const VSpace(Space.card),
          _addEventRow(l),
        ],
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
    // The percentage is the period's time-weighted return. When the engine
    // cannot compute one the amount stays, and the share is absent rather than
    // a simple percent wearing the TWR caption (`X43-PERIOD-HISTORY`).
    final percent = change?.percent;
    final share = percent == null
        ? null
        : change!.amount.isNegative
            ? formatPercent(percent)
            : '+${formatPercent(percent)}';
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
    final chart = _chart(l, view);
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

  /// SCREENS X43: the hero line for the selected period.
  ///
  /// 1D is the recorded session. A longer period draws the value history at
  /// its month ends, labelled by date (`X43-PERIOD-HISTORY`). Fewer than two
  /// points, or no recorded value, draws no line rather than a flat one.
  Widget? _chart(AppLocalizations l, PortfolioView view) {
    final points = <LinePoint>[
      if (_period == PortfolioPeriod.oneDay)
        for (final point in view.heroSeries)
          LinePoint(
            label: point.label,
            amount: point.amount == null ? null : wholeMoney(point.amount!),
          )
      else
        for (final point in view.pointsFor(_period))
          LinePoint(
            label: formatDate(point.date, DateStyle.short),
            amount: point.value == null ? null : wholeMoney(point.value!),
          ),
    ];
    if (points.length < 2 || points.every((LinePoint p) => p.amount == null)) {
      return null;
    }
    final hidden = HiddenAmountsScope.resolve(context, null);
    return ExcludeSemantics(
      child: AreaLineChart(
        title: l.x43Kicker,
        tone: ChartTone.heroBackground,
        variant: LineChartVariant.hero,
        mark: ChartMark.section,
        height: 148,
        hidden: hidden,
        points: points,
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

    final onCost = view.unrealisedPercent == null
        ? null
        : l.x43OnCost(formatPercent(view.unrealisedPercent!));
    return FactStrip(
      items: <FactStripItem>[
        FactStripItem(
          label: l.x43Unrealised,
          value: amountText(view.unrealised),
          meta: onCost,
        ),
        FactStripItem(
          label: l.x43Realised,
          value: amountText(view.realisedThisYear),
          meta: view.year == null ? null : l.x43InYear('${view.year}'),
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
    final groups = portfolioHoldingGroups(view, _filter);
    final keptCount = groups.fold<int>(0, (sum, g) => sum + g.holdings.length);
    final keptValue = _sumValue(groups, view.mainCurrency);
    final keptChange = _sumChange(groups, view.mainCurrency);
    final keptPercent = portfolioChangePercent(keptValue, keptChange);
    final listOnly = hidden || _holdingsView == _HoldingsView.list;

    return GlassCard(
      variant: GlassCardVariant.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _holdingsHeader(l, view, hidden),
          const VSpace(Space.m),
          _totalLine(
            l,
            view,
            keptValue,
            keptChange,
            keptPercent,
            keptCount,
            hidden,
          ),
          if (_filter.isFiltered) ...<Widget>[
            const VSpace(Space.xs),
            Text(
              _filterSummary(l, view),
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ],
          const VSpace(Space.s),
          if (view.value == null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s),
              child: Text(
                l.x43TotalMissing,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            ),
          if (listOnly)
            ..._list(l, groups)
          else ...<Widget>[
            if (_holdingsView == _HoldingsView.bubbles)
              BubblePack(
                items: _chartItems(l, groups),
                spokenLabel: _holdingsSpoken(l, groups),
              )
            else
              Treemap(
                items: <TreemapItem>[
                  for (final item in _chartItems(l, groups))
                    TreemapItem(
                      key: item.key,
                      label: item.label,
                      valueMinor: item.valueMinor,
                      changeMinor: item.changeMinor,
                    ),
                ],
                spokenLabel: _holdingsSpoken(l, groups),
              ),
            const VSpace(Space.xs),
            Text(
              l.x43BubbleKey,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _holdingsHeader(
    AppLocalizations l,
    PortfolioView view,
    bool hidden,
  ) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    final controls = <Widget>[
      if (!hidden) ...<Widget>[
        IconSegmentedControl(
          segments: <IconSegment>[
            IconSegment(
              icon: AppIcons.viewBubbles,
              semanticLabel: l.x43ViewBubbles,
            ),
            IconSegment(
              icon: AppIcons.viewList,
              semanticLabel: l.x43ViewList,
            ),
            IconSegment(
              icon: AppIcons.viewTree,
              semanticLabel: l.x43ViewTree,
            ),
          ],
          selectedIndex: _holdingsView.index,
          onChanged: (index) => setState(
            () => _holdingsView = _HoldingsView.values[index],
          ),
          groupLabel: l.x43ViewSpoken,
        ),
        const HSpace(Space.xs),
      ],
      AppIconButton(
        key: const ValueKey<String>('x43-filter'),
        icon: AppIcons.filter,
        semanticLabel: _filter.isFiltered ? l.x43FilterActive : l.x43Filter,
        variant: AppIconButtonVariant.plain,
        dot: _filter.isFiltered,
        onPressed: () => _openFilter(l, view),
      ),
    ];
    final title = MenuTitleButton(
      label: _groupTitle(l, _filter.grouping),
      semanticLabel: '${_groupTitle(l, _filter.grouping)}. ${l.x43GroupMenu}',
      onPressed: () => _chooseGrouping(l),
    );
    if (largeText) {
      // 200%: the title keeps its full width and the controls take a row of
      // their own. The icons keep their 44 pt targets and do not scale.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          title,
          const VSpace(Space.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: controls,
          ),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: title),
        const HSpace(Space.s),
        ...controls,
      ],
    );
  }

  Widget _totalLine(
    AppLocalizations l,
    PortfolioView view,
    Money? value,
    Money? change,
    Percent? percent,
    int count,
    bool hidden,
  ) {
    final tokens = context.tokens;
    final caption = !_filter.isFiltered
        ? l.x43HoldingsCount(count)
        : l.x43ShareOf(
            value == null
                ? l.wealthMissing
                : formatValueState(
                    ValueSpec.real(wholeMoney(value)),
                    hidden: hidden,
                    trimZeroFraction: true,
                  ).text,
            l.x43HoldingsCount(count),
          );
    final changeText = change == null
        ? l.wealthMissing
        : formatValueState(
            ValueSpec.real(wholeMoney(change)),
            hidden: hidden,
            sign: SignStyle.always,
            trimZeroFraction: true,
          ).text;
    final signedPercent = percent == null
        ? null
        : change != null && change.isNegative
            ? formatPercent(percent)
            : '+${formatPercent(percent)}';
    final gain = signedPercent == null
        ? changeText
        : '$changeText · $signedPercent ${l.x43PeriodToday}';
    final tone = change == null
        ? tokens.textSecondary
        : change.isNegative
            ? tokens.stateLoss
            : tokens.stateGain;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MoneyText(
                value == null
                    ? ValueSpec.missing(l.wealthMissing)
                    : ValueSpec.real(wholeMoney(value)),
                trimZeroFraction: true,
                style: AppText.numberS,
              ),
              const VSpace(Space.xxs),
              Text(
                caption,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            ],
          ),
        ),
        const HSpace(Space.s),
        Expanded(
          flex: 2,
          child: Text(
            gain,
            textAlign: TextAlign.end,
            style: AppText.caption.copyWith(color: tone),
          ),
        ),
      ],
    );
  }

  List<Widget> _list(
    AppLocalizations l,
    List<PortfolioHoldingGroup> groups,
  ) {
    if (_filter.grouping != PortfolioGrouping.holdings) {
      return <Widget>[
        for (final group in groups)
          SelectRow(
            name: _groupLabel(l, group),
            line: l.x43HoldingsCount(group.holdings.length),
            chevron: false,
            stackValue: true,
            trailing: _groupValue(l, group),
          ),
      ];
    }
    return <Widget>[
      for (final group in groups)
        for (final holding in group.holdings)
          SelectRow(
            name: holding.symbol,
            line: holding.name,
            chevron: widget.onOpenHolding != null,
            stackValue: true,
            semanticLabel: '${holding.symbol}. ${holding.name}',
            onTap: widget.onOpenHolding == null || holding.holdingId.isEmpty
                ? null
                : () => widget.onOpenHolding!(holding.holdingId),
            trailing: _holdingValue(l, holding),
          ),
    ];
  }

  Widget _groupValue(AppLocalizations l, PortfolioHoldingGroup group) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    final value = group.value == null
        ? l.wealthMissing
        : formatValueState(
            ValueSpec.real(wholeMoney(group.value!)),
            hidden: hidden,
            trimZeroFraction: true,
          ).text;
    final share = group.share == null ? null : formatPercent(group.share!);
    return Text(
      share == null ? value : '$value · $share',
      style: AppText.body.copyWith(color: tokens.textSecondary),
    );
  }

  List<BubbleItem> _chartItems(
    AppLocalizations l,
    List<PortfolioHoldingGroup> groups,
  ) {
    return <BubbleItem>[
      for (final group in groups)
        if (group.value != null && group.value!.minor > 0)
          BubbleItem(
            key: group.key,
            label: _groupLabel(l, group),
            valueMinor: group.value!.minor,
            changeMinor: group.change?.minor,
            changeLabel: _changePercentLabel(group),
            shareLabel:
                group.share == null ? null : formatPercent(group.share!),
          ),
    ];
  }

  String? _changePercentLabel(PortfolioHoldingGroup group) {
    final percent = group.changePercent;
    if (percent == null) {
      return null;
    }
    final negative = group.change?.isNegative ?? false;
    return negative ? formatPercent(percent) : '+${formatPercent(percent)}';
  }

  /// One spoken label with every value the bubbles show (AGENTS 6.9).
  String _holdingsSpoken(
    AppLocalizations l,
    List<PortfolioHoldingGroup> groups,
  ) {
    final hidden = HiddenAmountsScope.resolve(context, null);
    final parts = <String>[
      for (final group in groups)
        <String>[
          _groupLabel(l, group),
          group.value == null
              ? l.wealthMissing
              : formatValueState(
                  ValueSpec.real(wholeMoney(group.value!)),
                  hidden: hidden,
                  trimZeroFraction: true,
                ).text,
          group.change == null
              ? l.wealthMissing
              : formatValueState(
                  ValueSpec.real(wholeMoney(group.change!)),
                  hidden: hidden,
                  sign: SignStyle.always,
                  trimZeroFraction: true,
                ).text,
          if (group.share != null) formatPercent(group.share!),
        ].join(' '),
    ];
    return l.x43BubblesSpoken(parts.join('. '));
  }

  Money? _sumValue(
    List<PortfolioHoldingGroup> groups,
    Currency currency,
  ) {
    var total = Money.zero(currency);
    for (final group in groups) {
      final value = group.value;
      if (value == null) {
        return null;
      }
      total = total + value;
    }
    return total;
  }

  Money? _sumChange(
    List<PortfolioHoldingGroup> groups,
    Currency currency,
  ) {
    var total = Money.zero(currency);
    for (final group in groups) {
      for (final holding in group.holdings) {
        final change = holding.todayChange;
        if (change == null) {
          // Cash has no previous price and no change; it does not make the
          // kept change Missing.
          if (holding.assetClass == 'cash') {
            continue;
          }
          return null;
        }
        total = total + change;
      }
    }
    return total;
  }

  String _groupTitle(AppLocalizations l, PortfolioGrouping grouping) =>
      switch (grouping) {
        PortfolioGrouping.holdings => l.x43Holdings,
        PortfolioGrouping.sectors => l.x43GroupSectors,
        PortfolioGrouping.markets => l.x43GroupMarkets,
      };

  String _groupLabel(AppLocalizations l, PortfolioHoldingGroup group) {
    if (_filter.grouping == PortfolioGrouping.markets &&
        group.key == portfolioCashKey) {
      return l.x43CashLabel;
    }
    return group.label ?? l.x43GroupNotRecorded;
  }

  Future<void> _chooseGrouping(AppLocalizations l) async {
    final chosen = await showAppSheet<PortfolioGrouping>(
      context,
      title: l.x43GroupMenu,
      semanticLabel: l.x43GroupMenu,
      scrollable: false,
      children: <Widget>[
        for (final grouping in PortfolioGrouping.values)
          SelectRow(
            name: _groupTitle(l, grouping),
            semanticLabel: _groupTitle(l, grouping),
            chevron: false,
            onTap: () => Navigator.of(context).pop(grouping),
            trailing: grouping == _filter.grouping
                ? AppIcon(
                    data: AppIcons.check,
                    size: SizeTokens.iconM,
                    color: context.tokens.textPrimary,
                  )
                : null,
          ),
      ],
    );
    if (chosen == null || !mounted) {
      return;
    }
    setState(() => _filter = _filter.copyWith(grouping: chosen));
  }

  Future<void> _openFilter(AppLocalizations l, PortfolioView view) async {
    final accounts = <String, String>{};
    for (final holding in view.holdings) {
      if (holding.accountId.isEmpty) {
        continue;
      }
      accounts[holding.accountId] = holding.accountName ?? holding.accountId;
    }
    final result = await showFilterSheet(
      context,
      title: l.x43FilterTitle,
      semanticLabel: l.x43FilterTitle,
      doneLabel: l.x43FilterDone,
      groups: <FilterGroup>[
        FilterGroup(
          key: 'account',
          label: l.x43FilterAccount,
          choices: <FilterChoice>[
            FilterChoice(
              key: _allAccountsKey,
              label: l.x43FilterAllAccounts,
              selected: _filter.accountId == null,
            ),
            for (final entry in accounts.entries)
              FilterChoice(
                key: entry.key,
                label: entry.value,
                selected: _filter.accountId == entry.key,
              ),
          ],
        ),
        FilterGroup(
          key: 'asset',
          label: l.x43FilterAssetType,
          choices: <FilterChoice>[
            FilterChoice(
              key: _allAssetsKey,
              label: l.x43FilterAll,
              selected: _filter.assetClass == null,
            ),
            for (final assetClass in _assetClasses)
              FilterChoice(
                key: assetClass.key,
                label: assetClass.label(l),
                selected: _filter.assetClass == assetClass.key,
              ),
          ],
        ),
        FilterGroup(
          key: 'status',
          label: l.x43FilterStatus,
          caption: l.x43FilterUnavailable,
          choices: <FilterChoice>[
            FilterChoice(
              key: 'held',
              label: l.x43FilterHeldNow,
              selected: true,
            ),
            FilterChoice(
              key: 'sold',
              label: view.year == null
                  ? l.x43FilterSold
                  : l.x43FilterSoldIn('${view.year}'),
              enabled: false,
            ),
          ],
        ),
        FilterGroup(
          key: 'sort',
          label: l.x43FilterSortBy,
          choices: <FilterChoice>[
            FilterChoice(
              key: 'value',
              label: l.x43FilterValueNow,
              selected: _filter.sort == PortfolioHoldingSort.value,
            ),
            FilterChoice(
              key: 'gainPercent',
              label: l.x43FilterGainPercent,
              selected: _filter.sort == PortfolioHoldingSort.gainPercent,
            ),
            FilterChoice(key: 'gain', label: l.x43FilterGain, enabled: false),
            FilterChoice(
              key: 'invested',
              label: l.x43FilterInvested,
              enabled: false,
            ),
          ],
        ),
        FilterGroup(
          key: 'order',
          label: l.x43FilterOrder,
          choices: <FilterChoice>[
            FilterChoice(
              key: 'highest',
              label: l.x43FilterHighestFirst,
              selected: _filter.order == PortfolioHoldingOrder.highest,
            ),
            FilterChoice(
              key: 'lowest',
              label: l.x43FilterLowestFirst,
              selected: _filter.order == PortfolioHoldingOrder.lowest,
            ),
          ],
        ),
        FilterGroup(
          key: 'count',
          label: l.x43FilterCount,
          choices: <FilterChoice>[
            FilterChoice(
              key: 'all',
              label: l.x43FilterAll,
              selected: !_filter.firstFive,
            ),
            FilterChoice(
              key: 'five',
              label: l.x43FilterFirstFive,
              selected: _filter.firstFive,
            ),
          ],
        ),
      ],
    );
    if (result == null || !mounted) {
      return;
    }
    final account = result['account'];
    final asset = result['asset'];
    setState(() {
      _filter = _filter.copyWith(
        accountId: () => account == _allAccountsKey ? null : account,
        assetClass: () => asset == _allAssetsKey ? null : asset,
        sort: result['sort'] == 'gainPercent'
            ? PortfolioHoldingSort.gainPercent
            : PortfolioHoldingSort.value,
        order: result['order'] == 'lowest'
            ? PortfolioHoldingOrder.lowest
            : PortfolioHoldingOrder.highest,
        firstFive: result['count'] == 'five',
      );
    });
  }

  String _filterSummary(AppLocalizations l, PortfolioView view) {
    final parts = <String>[
      if (_filter.accountId != null)
        for (final holding in view.holdings)
          if (holding.accountId == _filter.accountId)
            holding.accountName ?? holding.accountId,
      if (_filter.assetClass != null)
        _assetClasses
            .firstWhere((item) => item.key == _filter.assetClass)
            .label(l),
      if (_filter.sort == PortfolioHoldingSort.gainPercent)
        l.x43FilterGainPercent,
      if (_filter.order == PortfolioHoldingOrder.lowest) l.x43FilterLowestFirst,
      if (_filter.firstFive) l.x43FilterFirstFive,
    ];
    return parts.toSet().join(' · ');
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

  Widget _addEventRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.c04RowName,
        line: l.c04RowLine,
        semanticLabel: '${l.c04RowName}. ${l.c04RowLine}',
        onTap: widget.onAddEvent,
      ),
    );
  }

  Widget _gainsRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43Gains,
        line: l.x43GainsLine,
        semanticLabel: '${l.x43Gains}. ${l.x43GainsLine}',
        onTap: widget.onOpenGains,
      ),
    );
  }

  Widget _dividendsRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43Dividends,
        line: l.x43DividendsLine,
        semanticLabel: '${l.x43Dividends}. ${l.x43DividendsLine}',
        onTap: widget.onOpenDividends,
      ),
    );
  }

  Widget _insightsRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43Insights,
        line: l.x43InsightsLine,
        semanticLabel: '${l.x43Insights}. ${l.x43InsightsLine}',
        onTap: widget.onOpenInsights,
      ),
    );
  }

  Widget _allocationRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43Allocation,
        line: l.x43AllocationLine,
        semanticLabel: '${l.x43Allocation}. ${l.x43AllocationLine}',
        onTap: widget.onOpenAllocation,
      ),
    );
  }

  Widget _returnsRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43Returns,
        line: l.x43ReturnsLine,
        semanticLabel: '${l.x43Returns}. ${l.x43ReturnsLine}',
        onTap: widget.onReturns,
        trailing: Text(
          l.x43ReturnsValue,
          style: AppText.body.copyWith(color: context.tokens.textSecondary),
        ),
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
