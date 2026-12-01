// X43b / X43c / X43d (SPEC 6.7; SCREENS X43b–X43d; flow F11): allocation.
//
// One grouping screen: Class, Market, Sector or Currency. The ring shows the
// whole and the groups, largest first; the key and the group rows carry whole
// percents that add to 100%. A Missing value makes the total and the shares
// Missing, never zero (SPEC 4.3). The screen writes nothing.

import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/investments/allocation.dart';
import '../../l10n/generated/app_localizations.dart';
import 'allocation_models.dart';
import 'portfolio_models.dart';

/// X43b, X43c, X43d: the allocation by class, market, sector and currency.
class X43bAllocation extends StatefulWidget {
  const X43bAllocation({
    required this.gateway,
    required this.onBack,
    this.grouping = AllocationGrouping.assetClass,
    this.view,
    super.key,
  });

  final PortfolioGateway gateway;
  final VoidCallback onBack;
  final AllocationGrouping grouping;

  /// Test and golden seam: a prepared view.
  final PortfolioView? view;

  @override
  State<X43bAllocation> createState() => _X43bAllocationState();
}

class _X43bAllocationState extends State<X43bAllocation> {
  late AllocationGrouping _grouping = widget.grouping;
  PortfolioView? _view;
  bool _loading = false;
  bool _lookThrough = false;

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
          semanticLabel: l.x43bBack,
          onPressed: widget.onBack,
        ),
        title: l.x43bTitle,
        dateLine: view == null ? null : _subline(l, view),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.x43bLoading, style: AppText.body)
        else if (view == null)
          Text(
            l.x43bUnavailable,
            style: AppText.body.copyWith(color: context.tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, PortfolioView view) {
    final allocation = allocationFor(view, _grouping);
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return <Widget>[
      Text(
        l.x43bGroupBy,
        style: AppText.labelCaps.copyWith(
          color: context.tokens.textSecondary,
        ),
      ),
      const VSpace(Space.xs),
      ChipRow(
        wrap: largeText,
        items: <ChipItem>[
          for (final grouping in AllocationGrouping.values)
            ChipItem(
              label: _groupLabel(l, grouping),
              semanticLabel: _groupLabel(l, grouping),
              selected: grouping == _grouping,
              onPressed: () => setState(() => _grouping = grouping),
            ),
        ],
      ),
      const VSpace(Space.card),
      _hero(l, allocation),
      if (_grouping == AllocationGrouping.sector) ...<Widget>[
        const VSpace(Space.card),
        _lookThroughRow(l),
      ],
      const VSpace(Space.card),
      _ring(l, allocation),
      const VSpace(Space.card),
      _groups(l, allocation),
      const VSpace(Space.card),
      _about(l),
      if (allocation.isMissing) ...<Widget>[
        const VSpace(Space.s),
        Text(
          l.x43bMissingNote,
          style: AppText.caption.copyWith(
            color: context.tokens.textSecondary,
          ),
        ),
      ],
    ];
  }

  Widget _hero(AppLocalizations l, AllocationView allocation) {
    final total = allocation.total;
    final largest = allocation.largest;
    final String? contextLine;
    if (largest == null || largest.share == null) {
      contextLine = allocation.isEmpty ? l.x46NoneRecorded : null;
    } else if (allocation.groups.length == 1) {
      contextLine = l.x43bOneGroup(
        _groupName(l, largest.key),
        formatPercent(largest.share!, decimals: 0),
      );
    } else {
      contextLine = l.x43bLargest(
        allocation.groups.length,
        _groupName(l, largest.key),
        formatPercent(largest.share!, decimals: 0),
      );
    }
    return ObHero(
      kicker: l.x43bKicker(_groupLabel(l, _grouping)),
      value: total == null
          ? ValueSpec.missing(l.wealthMissing)
          : ValueSpec.real(wholeMoney(total)),
      variant: ObHeroVariant.detail,
      minFontSize: 28,
      contextLine: contextLine,
      hiddenContextLine: contextLine,
    );
  }

  Widget _lookThroughRow(AppLocalizations l) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: ToggleRow(
        name: l.x43bLookThrough,
        description: _lookThrough ? l.x43bLookThroughOn : l.x43bLookThroughOff,
        value: _lookThrough,
        semanticLabel: '${l.x43bLookThrough}. ${l.x43bLookThroughOff}',
        onChanged: (bool value) => setState(() => _lookThrough = value),
      ),
    );
  }

  Widget _ring(AppLocalizations l, AllocationView allocation) {
    final title = l.x43bCardTitle(_groupLabel(l, _grouping));
    final slices = <RingSlice>[
      for (var i = 0; i < allocation.groups.length; i++)
        if (allocation.groups[i].value case final value?)
          RingSlice(
            name: _groupName(l, allocation.groups[i].key),
            value: value,
            mark: _mark(allocation.groups[i].key, i),
          ),
    ];
    final total = allocation.total;
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: title,
      meta: l.x43bShareOfValue,
      child: RingChart(
        title: title,
        period: l.x43bShareOfValue,
        slices: slices,
        centreValue: total == null ? l.wealthMissing : _wholeText(total),
        centreLabel: allocation.isEmpty
            ? null
            : l.x43bGroupCount(allocation.groups.length),
        emptyLabel: l.x46NoneRecorded,
      ),
    );
  }

  Widget _groups(AppLocalizations l, AllocationView allocation) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x43bGroups,
      variant: GlassCardVariant.list,
      child: allocation.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x46NoneRecorded,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            )
          : Column(
              children: <Widget>[
                for (var i = 0; i < allocation.groups.length; i++)
                  _groupRow(l, allocation.groups[i]),
              ],
            ),
    );
  }

  Widget _groupRow(AppLocalizations l, AllocationGroup group) {
    final tokens = context.tokens;
    final value = group.value;
    final share = group.share;
    final valueText = value == null
        ? l.wealthMissing
        : formatValueState(
            ValueSpec.real(wholeMoney(value)),
            trimZeroFraction: true,
          ).text;
    final trailing = share == null
        ? valueText
        : '$valueText · ${formatPercent(share, decimals: 0)}';
    return SelectRow(
      name: _groupName(l, group.key),
      line: group.symbols.join(' · '),
      chevron: false,
      stackValue: true,
      trailing: Text(
        trailing,
        style: AppText.body.copyWith(color: tokens.textSecondary),
      ),
    );
  }

  Widget _about(AppLocalizations l) {
    final tokens = context.tokens;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            _caption(l),
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.m),
          SelectRow(
            name: l.x43bTargetMix,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x43bTargetNotSet,
              style: AppText.body.copyWith(color: tokens.textSecondary),
            ),
          ),
          const VSpace(Space.xs),
          Text(
            l.x43bTargetCaption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  /// A whole amount without cents, for the hero line, the sub-line and the
  /// ring centre.
  String _wholeText(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        trimZeroFraction: true,
      ).text;

  String _caption(AppLocalizations l) => switch (_grouping) {
        AllocationGrouping.assetClass => l.x43bCaptionClass,
        AllocationGrouping.market => l.x43bCaptionMarket,
        AllocationGrouping.sector => l.x43bCaptionSector,
        AllocationGrouping.currency => l.x43bCaptionCurrency,
      };

  String _subline(AppLocalizations l, PortfolioView view) {
    final total = allocationFor(view, _grouping).total;
    return l.x43bSubline(
      total == null ? l.wealthMissing : _wholeText(total),
    );
  }

  /// DESIGN 2.4: the class grouping uses the class palette; the others use
  /// the categorical order. The name is always shown, so colour is never the
  /// only signal.
  ChartMark _mark(String key, int index) {
    if (_grouping != AllocationGrouping.assetClass) {
      return categoricalMark(index);
    }
    return switch (key) {
      'equityEtfs' => ChartMark.equityEtfs,
      'stocks' => ChartMark.stocks,
      'bonds' => ChartMark.bonds,
      'mutualFunds' => ChartMark.mutualFunds,
      'cash' => ChartMark.cash,
      'gold' => ChartMark.gold,
      _ => ChartMark.other,
    };
  }

  String _groupLabel(AppLocalizations l, AllocationGrouping grouping) =>
      switch (grouping) {
        AllocationGrouping.assetClass => l.x43bGroupClass,
        AllocationGrouping.market => l.x43bGroupMarket,
        AllocationGrouping.sector => l.x43bGroupSector,
        AllocationGrouping.currency => l.x43bGroupCurrency,
      };

  String _groupName(AppLocalizations l, String key) {
    return switch (_grouping) {
      AllocationGrouping.assetClass => switch (key) {
          'equityEtfs' => l.x43FilterEquityEtfs,
          'stocks' => l.x43FilterStocks,
          'bonds' => l.x43FilterBonds,
          'mutualFunds' => l.x43FilterMutualFunds,
          'cash' => l.x43CashLabel,
          'gold' => l.x43FilterGold,
          _ => key,
        },
      AllocationGrouping.market =>
        key == allocationCashMarket ? l.x43CashLabel : key,
      AllocationGrouping.sector =>
        key == allocationSectorNotRecorded ? l.x43GroupNotRecorded : key,
      AllocationGrouping.currency => key,
    };
  }
}
