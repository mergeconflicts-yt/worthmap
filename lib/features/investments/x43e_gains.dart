// X43e (SPEC 4.5, 6.7; SCREENS X43e; flow F11): gains and tax.
//
// The unrealised gain today and its per-holding bars, the realised gain and
// flows of the chosen period, the sales and the cost facts. It writes nothing
// and gives no advice. Missing is never 0 (SPEC 4.3).

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'gains_models.dart';
import 'x43j_glossary.dart';

/// X43e: unrealised gain, realised gain, dividends, fees and sales.
class X43eGains extends StatefulWidget {
  const X43eGains({
    required this.gateway,
    required this.onBack,
    this.onReturns,
    this.view,
    super.key,
  });

  final GainsGateway gateway;
  final VoidCallback onBack;

  /// Opens X43g, the returns screen.
  final VoidCallback? onReturns;

  /// Test and golden seam: a prepared view.
  final GainsView? view;

  @override
  State<X43eGains> createState() => _X43eGainsState();
}

class _X43eGainsState extends State<X43eGains> {
  GainsPeriod _period = GainsPeriod.thisYear;
  GainsView? _view;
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
          semanticLabel: l.x43eBack,
          onPressed: widget.onBack,
        ),
        title: l.x43eTitle,
        dateLine: view == null ? null : l.x43eSubline(view.currency.code),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.x43eLoading, style: AppText.body)
        else if (view == null)
          Text(
            l.x43eUnavailable,
            style: AppText.body.copyWith(color: context.tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, GainsView view) {
    return <Widget>[
      _chips(l, view),
      const VSpace(Space.card),
      _hero(l, view),
      const VSpace(Space.m),
      _facts(l, view),
      const VSpace(Space.card),
      _byHolding(l, view),
      const VSpace(Space.card),
      _sales(l, view),
      const VSpace(Space.card),
      _costFacts(l, view),
      const VSpace(Space.card),
      _glossaryRow(l, view),
      if (view.isMissing) ...<Widget>[
        const VSpace(Space.s),
        Text(
          l.x43eMissingNote,
          style: AppText.caption.copyWith(
            color: context.tokens.textSecondary,
          ),
        ),
      ],
    ];
  }

  Widget _chips(AppLocalizations l, GainsView view) {
    final largeText = MediaQuery.textScalerOf(context).scale(13) >= 13 * 1.3;
    return ChipRow(
      wrap: largeText,
      items: <ChipItem>[
        ChipItem(
          label: view.year.toString(),
          semanticLabel: view.year.toString(),
          selected: _period == GainsPeriod.thisYear,
          onPressed: () => setState(() => _period = GainsPeriod.thisYear),
        ),
        ChipItem(
          label: l.x43ePeriodAll,
          semanticLabel: l.x43ePeriodAll,
          selected: _period == GainsPeriod.allTime,
          onPressed: () => setState(() => _period = GainsPeriod.allTime),
        ),
      ],
    );
  }

  Widget _hero(AppLocalizations l, GainsView view) {
    final unrealised = view.unrealised;
    final percent = view.unrealisedPercent;
    final line = view.invested == null
        ? l.wealthMissing
        : l.x43eHeroLine(
            percent == null ? l.wealthMissing : _signedPercent(percent),
            _whole(view.invested!),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ObHero(
          kicker: l.x43eKicker,
          value: unrealised == null
              ? ValueSpec.missing(l.wealthMissing)
              : ValueSpec.real(unrealised),
          variant: ObHeroVariant.detail,
          minFontSize: 28,
          contextLine: line,
          hiddenContextLine: line,
        ),
      ],
    );
  }

  Widget _facts(AppLocalizations l, GainsView view) {
    return FactStrip(
      items: <FactStripItem>[
        FactStripItem(
          label: l.x43eRealised,
          value: _money(l, view.realisedFor(_period)),
          meta: _periodCaption(l, view),
        ),
        FactStripItem(
          label: l.x43eDividends,
          value: _money(l, view.dividendsFor(_period)),
          meta: _periodCaption(l, view),
        ),
        FactStripItem(
          label: l.x43eFees,
          value: _money(l, view.feesFor(_period)),
          meta: _periodCaption(l, view),
        ),
      ],
    );
  }

  Widget _byHolding(AppLocalizations l, GainsView view) {
    final tokens = context.tokens;
    final bars = <GainBar>[
      for (final holding in view.holdings)
        if (holding.gain case final gain?)
          GainBar(label: holding.symbol, amount: gain),
    ];
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x43eByHolding,
      meta: l.x43eHoldingsCount(bars.length),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GainBars(
            title: l.x43eByHolding,
            period: _periodCaption(l, view),
            bars: bars,
            emptyLabel: l.x46NoneRecorded,
          ),
          const VSpace(Space.s),
          Text(
            view.cash == null
                ? l.x43eNoCash
                : l.x43eCashCaption(_whole(view.cash!)),
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _sales(AppLocalizations l, GainsView view) {
    final tokens = context.tokens;
    final sales = view.salesFor(_period);
    final title = _period == GainsPeriod.thisYear
        ? l.x43eSalesTitle(view.year.toString())
        : l.x43eSalesAllTitle;
    return GlassCard(
      title: title,
      meta: _money(l, view.realisedFor(_period)),
      variant: GlassCardVariant.list,
      child: sales.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x43eNoSales,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            )
          : Column(
              children: <Widget>[
                for (final sale in sales)
                  SelectRow(
                    name: sale.symbol,
                    line: l.x43eSaleLine(
                      _shares(sale.quantity),
                      formatDate(sale.date, DateStyle.short),
                    ),
                    chevron: false,
                    stackValue: true,
                    trailing: Text(
                      _money(l, sale.gain),
                      style: AppText.numberXS.copyWith(
                        color: sale.gain == null || sale.gain!.isNegative
                            ? tokens.stateLoss
                            : tokens.stateGain,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _costFacts(AppLocalizations l, GainsView view) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x43eCostMethod,
            chevron: false,
            stackValue: true,
            trailing: Text(
              l.x43eAverageCost,
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
          SelectRow(
            name: l.x43eLotsTitle,
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.lots.toString(),
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
          SelectRow(
            name: l.x43eHeldOverTitle,
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.lotsOverOneYear.toString(),
              style: AppText.body.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glossaryRow(AppLocalizations l, GainsView view) {
    return GlassCard(
      variant: GlassCardVariant.list,
      child: SelectRow(
        name: l.x43eGlossary,
        line: l.x43eGlossaryLine,
        semanticLabel: '${l.x43eGlossary}. ${l.x43eGlossaryLine}',
        onTap: () => showGlossarySheet(context, gains: view),
      ),
    );
  }

  String _periodCaption(AppLocalizations l, GainsView view) =>
      _period == GainsPeriod.thisYear
          ? l.x43eInYear(view.year.toString())
          : l.x43eAllTime;

  String _money(AppLocalizations l, Money? value) =>
      value == null ? l.wealthMissing : _signed(value);

  String _signed(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        sign: SignStyle.always,
        trimZeroFraction: true,
      ).text;

  String _whole(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        trimZeroFraction: true,
      ).text;

  String _signedPercent(Percent percent) {
    final text = formatPercent(percent);
    return percent.value > Decimal.zero && !text.startsWith('+')
        ? '+$text'
        : text;
  }

  String _shares(Object value) {
    final text = value.toString();
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }
}
