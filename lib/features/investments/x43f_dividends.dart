// X43f (SPEC 4.5; SCREENS X43f; flow F11): dividends.
//
// The hero, the eighteen-month calendar (twelve received, six expected) and
// the dividends by holding with the yield on cost. It writes nothing. A total
// with no rate shows Missing, never zero (SPEC 4.3); an expected amount is an
// estimate and says so.

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app/portfolio_gateway.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/investments/dividends.dart';
import '../../l10n/generated/app_localizations.dart';
import 'dividend_models.dart';

/// X43f: the calendar, the totals and the holdings.
class X43fDividends extends StatefulWidget {
  const X43fDividends({
    required this.gateway,
    required this.onBack,
    this.view,
    super.key,
  });

  final DividendsGateway gateway;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared view.
  final DividendsView? view;

  @override
  State<X43fDividends> createState() => _X43fDividendsState();
}

class _X43fDividendsState extends State<X43fDividends> {
  DividendsView? _view;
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
          semanticLabel: l.x43fBack,
          onPressed: widget.onBack,
        ),
        title: l.x43fTitle,
        dateLine: view == null ? null : l.x43eSubline(view.currency.code),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.x43fLoading, style: AppText.body)
        else if (view == null)
          Text(
            l.x43fUnavailable,
            style: AppText.body.copyWith(color: context.tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l, DividendsView view) {
    final tokens = context.tokens;
    return <Widget>[
      _hero(l, view),
      const VSpace(Space.card),
      _calendar(l, view),
      const VSpace(Space.card),
      _byHolding(l, view),
      const VSpace(Space.card),
      Text(
        l.x43fCaption,
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      const VSpace(Space.xs),
      Text(
        l.x43fTaxNote,
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      if (view.isMissing) ...<Widget>[
        const VSpace(Space.s),
        Text(
          l.x43fMissingNote,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
      ],
    ];
  }

  Widget _hero(AppLocalizations l, DividendsView view) {
    final received = view.receivedThisYear;
    final parts = <String>[
      if (view.holdingCount > 0) l.x43fFromHoldings(view.holdingCount),
      if (view.last12Months != null) l.x43fLast12(_whole(view.last12Months!)),
      if (view.expectedNext6Months != null)
        l.x43fNext6(_whole(view.expectedNext6Months!))
      else
        l.x43fNoEstimate,
    ];
    final line = parts.join(' · ');
    return ObHero(
      kicker: l.x43fKicker(view.year.toString()),
      value: received == null
          ? ValueSpec.missing(l.wealthMissing)
          : ValueSpec.real(wholeMoney(received)),
      variant: ObHeroVariant.detail,
      minFontSize: 28,
      contextLine: line.isEmpty ? l.x46NoneRecorded : line,
      hiddenContextLine: line.isEmpty ? null : line,
    );
  }

  Widget _calendar(AppLocalizations l, DividendsView view) {
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x43fCalendar,
      meta: l.x43fCalendarMeta,
      child: DividendCalendar(
        title: l.x43fCalendar,
        period: l.x43fCalendarMeta,
        cells: <DividendCell>[
          for (final month in view.months)
            DividendCell(
              month: month.month,
              amount: month.amount,
              expected: month.state == DividendMonthState.expected,
            ),
        ],
        emptyLabel: l.x46NoneRecorded,
      ),
    );
  }

  Widget _byHolding(AppLocalizations l, DividendsView view) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x43fByHolding,
      meta: l.x43fByHoldingMeta(view.year.toString()),
      variant: GlassCardVariant.list,
      child: view.holdings.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x46NoneRecorded,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            )
          : Column(
              children: <Widget>[
                for (final holding in view.holdings)
                  SelectRow(
                    name: holding.symbol,
                    line: holding.name,
                    chevron: false,
                    stackValue: true,
                    trailing: Text(
                      _holdingValue(l, holding),
                      style: AppText.body.copyWith(color: tokens.textSecondary),
                    ),
                  ),
              ],
            ),
    );
  }

  String _holdingValue(AppLocalizations l, HoldingDividend holding) {
    final dividends = holding.dividends;
    final value = dividends == null ? l.wealthMissing : _whole(dividends);
    final percent = holding.yieldOnCost;
    if (percent == null) {
      return value;
    }
    return '$value · ${formatPercent(_percent(percent))}';
  }

  Percent _percent(Decimal fraction) => Percent.fromFraction(fraction);

  String _whole(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        trimZeroFraction: true,
      ).text;
}
