// X43j (SPEC 4.5; SCREENS X43j; flow F11): what the numbers mean.
//
// A sheet of plain-word definitions from SPEC 4.5, with the current value of
// each measure where the read knows it. It writes nothing. A value with no
// records shows Missing, never 0% (SPEC 4.3).

import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/returns/returns.dart';
import '../../l10n/generated/app_localizations.dart';
import 'gains_models.dart';
import 'returns_models.dart';

/// X43j: the definition list, opened as a sheet by X43e and X43g.
class X43jGlossary extends StatelessWidget {
  const X43jGlossary({
    required this.onDone,
    this.gains,
    this.returns,
    this.onReturns,
    super.key,
  });

  /// The gains read, when the caller has it.
  final GainsView? gains;

  /// The returns row of the caller's period, when the caller has it.
  final ReturnsRow? returns;

  /// Opens X43g from the sheet.
  final VoidCallback? onReturns;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l.x43jSubline,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
        const VSpace(Space.card),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _term(
                context,
                l,
                l.x43jInvested,
                _money(l, gains?.invested),
                l.x43jInvestedDef,
              ),
              _term(
                context,
                l,
                l.x43jUnrealised,
                _money(l, gains?.unrealised),
                l.x43jUnrealisedDef,
              ),
              _term(
                context,
                l,
                l.x43jRealised,
                _realisedValue(l),
                l.x43jRealisedDef,
              ),
              _term(
                context,
                l,
                l.x43jTotal,
                _totalValue(l),
                l.x43jTotalDef,
              ),
              _term(context, l, l.x43jTwr, _twrValue(l), l.x43jTwrDef),
              _term(
                context,
                l,
                l.x43jXirr,
                _xirrValue(l),
                l.x43jXirrDef,
              ),
              _term(
                context,
                l,
                l.x43jCagr,
                _cagrValue(l),
                l.x43jCagrDef,
              ),
              _term(
                context,
                l,
                l.x43jYield,
                l.wealthMissing,
                l.x43jYieldDef,
              ),
              _term(
                context,
                l,
                l.x43jMissing,
                null,
                l.x43jMissingDef,
                divider: false,
              ),
            ],
          ),
        ),
        if (onReturns != null) ...<Widget>[
          const VSpace(Space.card),
          GlassCard(
            variant: GlassCardVariant.list,
            child: SelectRow(
              name: l.x43jReturns,
              line: l.x43jReturnsLine,
              semanticLabel: '${l.x43jReturns}. ${l.x43jReturnsLine}',
              onTap: onReturns,
            ),
          ),
        ],
        const VSpace(Space.s),
        Text(
          l.x43jCaption,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
        const VSpace(Space.card),
        AppButton(label: l.x43jDone, onPressed: onDone),
      ],
    );
  }

  Widget _term(
    BuildContext context,
    AppLocalizations l,
    String term,
    String? value,
    String definition, {
    bool divider = true,
  }) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                term,
                style: AppText.bodyStrong.copyWith(color: tokens.textPrimary),
              ),
            ),
            if (value != null) ...<Widget>[
              const HSpace(Space.s),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: AppText.numberXS.copyWith(color: tokens.textPrimary),
                ),
              ),
            ],
          ],
        ),
        const VSpace(Space.xxs),
        Text(
          definition,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
        if (divider) ...<Widget>[
          const VSpace(Space.s),
          Divider(height: 1, color: tokens.borderDivider),
          const VSpace(Space.s),
        ],
      ],
    );
  }

  String? _money(AppLocalizations l, Money? value) => value == null
      ? null
      : formatValueState(
          ValueSpec.real(wholeMoney(value)),
          trimZeroFraction: true,
        ).text;

  String? _realisedValue(AppLocalizations l) {
    final gains = this.gains;
    if (gains == null) {
      return null;
    }
    final year = gains.realisedThisYear;
    final all = gains.realisedAllTime;
    if (year == null || all == null) {
      return null;
    }
    return '${_signed(year)} ${l.x43eInYear(gains.year.toString())} · '
        '${l.x43jAllTime} ${_signed(all)}';
  }

  String? _totalValue(AppLocalizations l) {
    final gains = this.gains;
    if (gains == null) {
      return null;
    }
    final unrealised = gains.unrealised;
    final realised = gains.realisedAllTime;
    final dividends = gains.dividendsAllTime;
    if (unrealised == null || realised == null || dividends == null) {
      return null;
    }
    return _signed(unrealised + realised + dividends);
  }

  String? _twrValue(AppLocalizations l) => _returnText(
        l,
        returns?.result?.cumulativeTwr,
      );

  String? _xirrValue(AppLocalizations l) => _returnText(
        l,
        returns?.result?.moneyWeighted,
      );

  String? _cagrValue(AppLocalizations l) => _returnText(
        l,
        returns?.result?.annualisedTwr,
      );

  String? _returnText(AppLocalizations l, ReturnValue? value) =>
      switch (value) {
        AvailableReturn(:final percent) => _signedPercent(percent),
        NotAvailableReturn() => l.x43gNotAvailable,
        MissingReturn() => l.wealthMissing,
        null => null,
      };

  String _signed(Money value) => formatValueState(
        ValueSpec.real(wholeMoney(value)),
        sign: SignStyle.always,
        trimZeroFraction: true,
      ).text;

  String _signedPercent(Percent percent) {
    final text = formatPercent(percent);
    return percent.value > Percent.zero.value && !text.startsWith('+')
        ? '+$text'
        : text;
  }
}

/// Opens X43j as a sheet over the caller.
Future<void> showGlossarySheet(
  BuildContext context, {
  GainsView? gains,
  ReturnsRow? returns,
  VoidCallback? onReturns,
}) {
  final l = AppLocalizations.of(context);
  return showAppSheet<void>(
    context,
    title: l.x43jTitle,
    semanticLabel: l.x43jTitle,
    children: <Widget>[
      X43jGlossary(
        gains: gains,
        returns: returns,
        onReturns: onReturns,
        onDone: () => Navigator.of(context).pop(),
      ),
    ],
  );
}
