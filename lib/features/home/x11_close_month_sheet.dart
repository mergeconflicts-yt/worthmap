// X11 (SPEC 6.9; SCREENS X11; DECISIONS `CLOSE-HOME-ROW`): the close month as
// a sheet.
//
// Home keeps the net worth hero. In the first days of a month the close month
// opens as a sheet instead of taking the hero: the kept number, the split and
// the net worth at the close, with one action to the close.
library;

import 'package:flutter/material.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import '../plan/close_summary.dart';

/// The sheet content. It is public so a golden can render it directly.
class X11CloseMonthSheet extends StatelessWidget {
  const X11CloseMonthSheet({
    required this.summary,
    required this.closed,
    required this.onCloseMonth,
    super.key,
  });

  final MonthSummary summary;

  /// True when a saved revision exists for the month.
  final bool closed;

  /// Opens X70 from the sheet.
  final VoidCallback onCloseMonth;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final monthName = formatMonthLongYear(summary.month);
    final percent = summary.keptPercent;
    final previous = summary.previousKeptPercent;
    final line = percent == null
        ? l.x11LineNoShare(monthName)
        : closed
            ? l.x11LineClosed(
                monthName,
                formatPercent(percent),
                previous == null ? l.wealthMissing : formatPercent(previous),
              )
            : l.x11LineOpen(
                monthName,
                formatPercent(percent),
                previous == null ? l.wealthMissing : formatPercent(previous),
              );
    // ignore: unnecessary_statements
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ObHero(
          value: summary.kept == null
              ? ValueSpec.missing(l.wealthMissing)
              : ValueSpec.real(wholeMoney(summary.kept!)),
          contextLine: line,
          minFontSize: 28,
        ),
        if (summary.spent != null && summary.kept != null) ...<Widget>[
          const VSpace(Space.m),
          SplitBar(
            title: l.x11SplitKept,
            period: monthName,
            parts: <SplitBarPart>[
              SplitBarPart(
                name: l.x11SplitOut,
                amount: summary.spent!,
                mark: ChartMark.spending,
              ),
              SplitBarPart(
                name: l.x11SplitKept,
                amount: summary.kept!,
                mark: ChartMark.moneyIn,
              ),
            ],
            columns: <String>[l.x11SplitOut, l.x11SplitKept],
          ),
        ],
        if (summary.netWorth != null) ...<Widget>[
          const VSpace(Space.m),
          SelectRow(
            name: l.x11NetWorth,
            value: formatMoney(summary.netWorth!),
            chevron: false,
            semanticLabel:
                '${l.x11NetWorth}. ${formatMoney(summary.netWorth!)}',
          ),
        ],
        const VSpace(Space.l),
        AppButton(
          label: l.x11OpenClose(monthName),
          onPressed: onCloseMonth,
        ),
      ],
    );
  }
}

/// Opens the close month sheet.
Future<void> showX11CloseMonth(
  BuildContext context, {
  required MonthSummary summary,
  required bool closed,
  required VoidCallback onCloseMonth,
}) {
  final l = AppLocalizations.of(context);
  final monthName = formatMonthLongYear(summary.month);
  return showAppSheet<void>(
    context,
    title: l.x11Kicker(monthName),
    semanticLabel: l.x11Kicker(monthName),
    children: <Widget>[
      X11CloseMonthSheet(
        summary: summary,
        closed: closed,
        onCloseMonth: onCloseMonth,
      ),
    ],
  );
}
