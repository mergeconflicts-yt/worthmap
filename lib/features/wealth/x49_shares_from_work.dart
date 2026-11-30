// X49 (SPEC 6.6, 9.5; SCREENS X49; flow F13): shares from work.
//
// The next 12 months of vests and share purchases as Expected, the value at
// today's price with Est., the unvested shares, the tax withheld in the year
// and the share of net worth. The screen writes nothing: a passed vest date
// becomes an Inbox item, and the confirmation records the shares and the
// withholding (F13). A missing price shows Missing, never zero.
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app/equity_gateway.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

class X49SharesFromWork extends StatefulWidget {
  const X49SharesFromWork({
    required this.gateway,
    required this.onBack,
    this.view,
    super.key,
  });

  final EquityGateway gateway;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared view.
  final EquityView? view;

  @override
  State<X49SharesFromWork> createState() => _X49SharesFromWorkState();
}

class _X49SharesFromWorkState extends State<X49SharesFromWork> {
  EquityView? _view;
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
        _failed = false;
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
        title: l.x49Title,
        dateLine: view == null ? null : _subline(l, view),
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (_failed)
          Text(
            l.x49Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else if (view == null)
          Text(
            l.x49NoGrant,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else
          ..._body(l, view),
      ],
    );
  }

  String _subline(AppLocalizations l, EquityView view) {
    final plan = switch (view.planKind) {
      'rsu' => l.x49PlanEmployer,
      'espp' => l.x49PlanShare,
      'option' => l.x49PlanOption,
      _ => l.x49PlanOther,
    };
    return '${view.symbol} · $plan · ${view.currency}';
  }

  List<Widget> _body(AppLocalizations l, EquityView view) {
    final hidden = HiddenAmountsScope.resolve(context, null);
    final totalShares = _sumShares(view);
    final price = view.price;
    return <Widget>[
      ObHero(
        kicker: l.x49Kicker.toUpperCase(),
        value: view.expectedValue == null
            ? ValueSpec.missing(l.wealthMissing)
            : ValueSpec.estimated(
                wholeMoney(view.expectedValue!),
                l.wealthEstimated,
              ),
        contextLine: price == null
            ? l.x49Shares(_shares(totalShares))
            : '${l.x49Shares(_shares(totalShares))} '
                '${l.x49AtPrice(_price(price, hidden))}.',
      ),
      const VSpace(Space.l),
      _upcoming(l, view, totalShares),
      const VSpace(Space.card),
      _facts(l, view),
      const VSpace(Space.card),
      _confirm(l, view),
    ];
  }

  Widget _upcoming(AppLocalizations l, EquityView view, Decimal totalShares) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    return GlassCard(
      title: l.x49Coming,
      meta: l.x49Shares(_shares(totalShares)),
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          for (final event in view.upcoming)
            SelectRow(
              name: formatDate(event.date, DateStyle.short),
              line: l.x49EventLine(
                event.isPurchase ? l.x49SharePurchase : l.x49Vest,
                _shares(event.shares),
              ),
              chevron: false,
              trailing: Text(
                event.value == null
                    ? l.wealthMissing
                    : '${_money(event.value!, hidden)} ${l.wealthEstimated}',
                style: AppText.numberXS.copyWith(color: tokens.textPrimary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _facts(AppLocalizations l, EquityView view) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    final unit = view.price?.times(view.unvestedShares);
    final ofNetWorth = view.ofNetWorth;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x49Unvested,
            line: unit == null
                ? l.wealthMissing
                : '${_money(unit, hidden)} ${l.wealthEstimated}',
            chevron: false,
            stackValue: true,
            trailing: Text(
              _shares(view.unvestedShares),
              style: AppText.numberXS.copyWith(color: tokens.textPrimary),
            ),
          ),
          SelectRow(
            name: l.x49TaxWithheld,
            line: view.taxYear == null ? null : l.x49OnVests('${view.taxYear}'),
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.taxWithheldMinor == null
                  ? l.wealthMissing
                  : _money(
                      Money.fromMinor(
                        view.taxWithheldMinor!,
                        Currency.of(view.currency),
                      ),
                      hidden,
                    ),
              style: AppText.numberXS.copyWith(color: tokens.textPrimary),
            ),
          ),
          SelectRow(
            name: l.x49OfNetWorth,
            line: l.x49InSymbol(view.symbol),
            chevron: false,
            stackValue: true,
            trailing: Text(
              ofNetWorth == null ? l.wealthMissing : _percent(ofNetWorth),
              style: AppText.numberXS.copyWith(color: tokens.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _confirm(AppLocalizations l, EquityView view) {
    final tokens = context.tokens;
    final hidden = HiddenAmountsScope.resolve(context, null);
    final held = view.heldShares;
    return GlassCard(
      title: l.x49ConfirmTitle,
      meta: l.x49ConfirmMeta,
      variant: GlassCardVariant.list,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l.x49ConfirmLine,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.s),
          SelectRow(
            name: view.symbol,
            line: held == null ? null : l.x49HeldNow(_shares(held)),
            chevron: false,
            stackValue: true,
            trailing: Text(
              view.heldValue == null
                  ? l.wealthMissing
                  : _money(view.heldValue!, hidden),
              style: AppText.numberXS.copyWith(color: tokens.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Decimal _sumShares(EquityView view) {
    var total = Decimal.zero;
    for (final event in view.upcoming) {
      total += event.shares;
    }
    return total;
  }

  String _shares(Decimal value) => value.toString();

  String _percent(Percent value) => formatPercent(value);

  /// A price keeps its cents; a value rounds to the whole unit.
  String _price(Money amount, bool hidden) => hidden
      ? formatValueState(ValueSpec.real(amount), hidden: true).text
      : formatMoney(amount);

  String _money(Money amount, bool hidden) => formatValueState(
        ValueSpec.real(wholeMoney(amount)),
        hidden: hidden,
        trimZeroFraction: true,
      ).text;
}
