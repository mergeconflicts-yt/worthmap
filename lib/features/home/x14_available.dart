// X14 (SPEC 4.4; SCREENS X14): how the available amount adds up.
//
// A sheet over Home. It shows cash you can use, the payments due in the read
// window and the difference. It reads one prepared summary, writes nothing and
// shows Missing where a value is not known (SPEC 4.3).
library;

import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/periods/period_math.dart';
import '../../l10n/generated/app_localizations.dart';
import 'home_models.dart';

/// Opens X14 over Home.
Future<void> showAvailableSheet(
  BuildContext context, {
  required HomeSummary summary,
  required LocalDate today,
}) {
  final l = AppLocalizations.of(context);
  final tokens = context.tokens;
  final horizon = formatDate(addDays(today, 30), DateStyle.short);
  final currency = Currency.of(summary.currencyCode);
  final available = homeAvailableMinor(summary);
  final due = homeDueMinor(summary);
  final dueCount =
      summary.upcoming.where((item) => (item.amountMinor ?? 0) < 0).length;
  String money(int? minor) => minor == null
      ? l.wealthMissing
      : formatMoney(
          Money.fromMinor(minor, currency),
          trimZeroFraction: true,
        );
  final availableText = money(available);
  final parts = <SplitBarPart>[
    if (available != null && available > 0)
      SplitBarPart(
        name: l.x14Available,
        amount: Money.fromMinor(available, currency),
        mark: ChartMark.moneyIn,
      ),
    if (due != null && due < 0)
      SplitBarPart(
        name: l.x14Due,
        amount: Money.fromMinor(-due, currency),
        mark: ChartMark.spending,
      ),
  ];

  return showAppSheet<void>(
    context,
    title: l.x14Title(availableText),
    semanticLabel: l.x14Spoken(horizon),
    children: <Widget>[
      Text(
        availableText,
        style: AppText.numberL.copyWith(color: tokens.textPrimary),
      ),
      const VSpace(Space.xs),
      Text(
        l.x14Line(
          money(summary.cashMinor),
          money(due == null ? null : -due),
          horizon,
        ),
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      if (parts.length > 1) ...<Widget>[
        const VSpace(Space.m),
        SplitBar(
          title: l.x14Available,
          period: horizon,
          parts: parts,
          columns: <String>[
            l.paymentSplitColumnPart,
            l.paymentSplitColumnAmount,
            l.paymentSplitColumnShare,
          ],
        ),
      ],
      const VSpace(Space.card),
      GlassCard(
        variant: GlassCardVariant.list,
        title: l.x14CashTitle,
        meta: l.x14CashMeta(money(summary.cashMinor)),
        child: Column(
          children: <Widget>[
            for (final account in summary.cashAccounts)
              SelectRow(
                name: account.name,
                line: account.institution,
                chevron: false,
                trailing: Text(
                  money(account.balanceMinor),
                  style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                ),
              ),
            if (summary.cashAccounts.isEmpty)
              SelectRow(
                name: l.wealthMissing,
                chevron: false,
              ),
          ],
        ),
      ),
      const VSpace(Space.card),
      GlassCard(
        variant: GlassCardVariant.list,
        title: l.x14DueTitle(horizon),
        meta: l.x14DueMeta(
          money(due == null ? null : -due),
          dueCount,
        ),
        child: Column(
          children: <Widget>[
            for (final item in summary.upcoming)
              if ((item.amountMinor ?? 0) < 0)
                SelectRow(
                  name: item.name,
                  line: formatDate(item.date, DateStyle.short),
                  chevron: false,
                  trailing: Text(
                    money(item.amountMinor),
                    style: AppText.bodyS.copyWith(color: tokens.textPrimary),
                  ),
                ),
          ],
        ),
      ),
      const VSpace(Space.m),
      Text(
        l.x14Caption,
        style: AppText.caption.copyWith(color: tokens.textSecondary),
      ),
      const VSpace(Space.l),
      AppButton(
        label: l.x14Done,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}
