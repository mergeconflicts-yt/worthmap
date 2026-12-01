// X40b (SPEC 4.6; SCREENS X40b): About net worth.
//
// A sheet over Home and Wealth. It explains the number: what it is, the parts
// it adds up from, the period, the currency and the account coverage. It reads
// one Wealth view and writes nothing; Missing stays Missing (SPEC 4.3).
//
// The four-part change card (You kept, Markets, Currency, Values) waits for the
// net worth bridge read (DECISIONS `P4-HOME-ABOUT`).
library;

import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/numbers/net_worth_bridge.dart';
import '../../l10n/generated/app_localizations.dart';
import '../wealth/wealth_models.dart';
import '../wealth/x40_wealth.dart';

/// Opens X40b over the current screen.
Future<void> showAboutNetWorthSheet(
  BuildContext context, {
  required LocalDate today,
  required String currencyCode,
  required int accountCount,
  WealthView? view,
  NetWorthBridgeResult? bridge,
}) {
  final l = AppLocalizations.of(context);
  final tokens = context.tokens;
  final currency = Currency.of(currencyCode);
  String money(int? minor) => minor == null
      ? l.wealthMissing
      : formatMoney(
          wholeMoney(Money.fromMinor(minor, currency)),
          trimZeroFraction: true,
        );
  final own = view?.ownMinor;
  final owe = view?.oweMinor;
  final types = <WealthType>[
    ...?view?.ownTypes,
    ...?view?.oweTypes,
  ];

  return showAppSheet<void>(
    context,
    title: l.x40bTitle,
    semanticLabel: l.x40bTitle,
    children: <Widget>[
      Text(
        l.x40bKicker(formatDate(today, DateStyle.short)).toUpperCase(),
        style: AppText.labelCaps.copyWith(
          color: tokens.role(context.section).text,
        ),
      ),
      const VSpace(Space.s),
      FactStrip(
        items: <FactStripItem>[
          FactStripItem(
            label: l.x40bPeriod,
            value: formatDate(today, DateStyle.short),
          ),
          FactStripItem(label: l.x40bCurrency, value: currencyCode),
          FactStripItem(
            label: l.x40bCoverage,
            value: l.x40bCoverageValue(accountCount),
          ),
        ],
      ),
      const VSpace(Space.l),
      Text(
        money(view?.netWorthMinor),
        style: AppText.numberL.copyWith(color: tokens.textPrimary),
      ),
      const VSpace(Space.xs),
      Text(
        l.x40bLine(money(own), money(owe)),
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      const VSpace(Space.card),
      _changeCard(l, tokens, currency, bridge),
      const VSpace(Space.card),
      GlassCard(
        variant: GlassCardVariant.list,
        title: l.x40bPartsTitle,
        meta: '${types.length}',
        child: Column(
          children: <Widget>[
            for (final type in types)
              SelectRow(
                name: wealthTypeLabel(
                  l,
                  type.kind,
                  owed: view?.oweTypes.contains(type) ?? false,
                ),
                chevron: false,
                trailing: Text(
                  money(type.amountMinor),
                  style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                ),
              ),
            if (types.isEmpty) SelectRow(name: l.wealthMissing, chevron: false),
          ],
        ),
      ),
      const VSpace(Space.m),
      Text(
        l.x40bCaption,
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      const VSpace(Space.l),
      AppButton(
        label: l.x40bDone,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

Widget _changeCard(
  AppLocalizations l,
  ContourTokens tokens,
  Currency currency,
  NetWorthBridgeResult? bridge,
) {
  String signed(int minor) => formatMoney(
        Money.fromMinor(minor, currency),
        sign: SignStyle.always,
        trimZeroFraction: true,
      );
  if (bridge is NetWorthBridgeAvailable) {
    final b = bridge.bridge;
    final share = b.changeShare;
    final meta = share == null
        ? l.x40bChangeMetaAmount(signed(b.change.minor))
        : l.x40bChangeMeta(signed(b.change.minor), '+${formatPercent(share)}');
    final parts = <(String, int)>[
      if (b.kept.minor != 0) (l.x40bKept, b.kept.minor),
      if (b.markets.minor != 0) (l.x40bMarkets, b.markets.minor),
      if (b.currency.minor != 0) (l.x40bCurrency, b.currency.minor),
      if (b.values.minor != 0) (l.x40bValues, b.values.minor),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GlassCard(
          variant: GlassCardVariant.list,
          title: l.x40bChangeTitle,
          meta: meta,
          child: Column(
            children: <Widget>[
              for (final part in parts)
                SelectRow(
                  name: part.$1,
                  chevron: false,
                  trailing: Text(
                    signed(part.$2),
                    style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                  ),
                ),
            ],
          ),
        ),
        const VSpace(Space.xs),
        Text(
          l.x40bChangeCaption(
            formatValueState(ValueSpec.real(b.opening)).text,
            formatValueState(ValueSpec.real(b.closing)).text,
          ),
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
      ],
    );
  }
  final word = bridge is NetWorthBridgeNotBalanced
      ? l.x43gNotAvailable
      : l.wealthMissing;
  return GlassCard(
    variant: GlassCardVariant.list,
    title: l.x40bChangeTitle,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SelectRow(name: word, chevron: false),
        const VSpace(Space.xs),
        Text(
          l.x40bChangeMissing,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
      ],
    ),
  );
}
