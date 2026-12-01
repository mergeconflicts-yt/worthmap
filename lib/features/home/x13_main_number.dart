// X13 (SPEC 4.4, 5.5; SCREENS X13): the main number on Home.
//
// A sheet over Settings. It edits a copy and returns the chosen number; it
// writes nothing. A value that is Missing shows Missing, never zero (SPEC
// 4.3). The available option uses the read window until the calendar carries
// the next income date (`X10-DUE-BASIS`).
library;

import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/periods/period_math.dart';
import '../../l10n/generated/app_localizations.dart';
import 'home_main_number.dart';
import 'home_models.dart';

/// Opens X13 and returns the chosen main number, or null when dismissed.
Future<HomeMainNumber?> showMainNumberSheet(
  BuildContext context, {
  required HomeMainNumber selected,
  required HomeSummary? summary,
  required LocalDate today,
}) {
  final l = AppLocalizations.of(context);
  return showAppSheet<HomeMainNumber>(
    context,
    title: l.x13Title,
    semanticLabel: l.x13Spoken,
    children: <Widget>[
      _X13Body(selected: selected, summary: summary, today: today),
    ],
  );
}

class _X13Body extends StatefulWidget {
  const _X13Body({
    required this.selected,
    required this.summary,
    required this.today,
  });

  final HomeMainNumber selected;
  final HomeSummary? summary;
  final LocalDate today;

  @override
  State<_X13Body> createState() => _X13BodyState();
}

class _X13BodyState extends State<_X13Body> {
  late HomeMainNumber _choice = widget.selected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final horizon = formatDate(addDays(widget.today, 30), DateStyle.short);
    final summary = widget.summary;
    final currency =
        summary == null ? Currency.usd : Currency.of(summary.currencyCode);
    final cash = summary?.cashMinor;
    final netWorth = summary?.netWorthMinor;
    final spent = summary?.spentMinor;
    final limit = summary?.limitMinor;
    final available = summary == null ? null : homeAvailableMinor(summary);
    String money(int? minor) => minor == null
        ? l.wealthMissing
        : formatMoney(
            wholeMoney(Money.fromMinor(minor, currency)),
            trimZeroFraction: true,
          );

    Widget option({
      required HomeMainNumber value,
      required String name,
      required String line,
      required String amount,
    }) {
      final selected = value == _choice;
      return SelectRow(
        name: name,
        line: line,
        semanticLabel: selected ? l.x13Selected(name) : '$name. $line',
        stackValue: true,
        onTap: () => setState(() => _choice = value),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              amount,
              style: AppText.bodyS.copyWith(color: tokens.textPrimary),
            ),
            if (selected) ...<Widget>[
              const HSpace(Space.xs),
              AppIcon(
                data: AppIcons.check,
                size: SizeTokens.iconS,
                color: tokens.stateGain,
              ),
            ],
          ],
        ),
      );
    }

    final choiceName = switch (_choice) {
      HomeMainNumber.availableUntil => l.x13AvailableName(horizon),
      HomeMainNumber.netWorth => l.x13NetWorthName,
      HomeMainNumber.spentThisMonth => l.x13SpentName,
      HomeMainNumber.cash => l.x13CashName,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        option(
          value: HomeMainNumber.availableUntil,
          name: l.x13AvailableName(horizon),
          line: l.x13AvailableLine(horizon),
          amount: money(available),
        ),
        option(
          value: HomeMainNumber.netWorth,
          name: l.x13NetWorthName,
          line: l.x13NetWorthLine,
          amount: money(netWorth),
        ),
        option(
          value: HomeMainNumber.spentThisMonth,
          name: l.x13SpentName,
          line: l.x13SpentLine(money(limit)),
          amount: money(spent),
        ),
        option(
          value: HomeMainNumber.cash,
          name: l.x13CashName,
          line: l.x13CashLine,
          amount: money(cash),
        ),
        const VSpace(Space.m),
        Text(
          l.x13Caption,
          style: AppText.caption.copyWith(color: tokens.textSecondary),
        ),
        const VSpace(Space.l),
        AppButton(
          label: l.x13Use(choiceName),
          onPressed: () => Navigator.of(context).pop(_choice),
        ),
        const VSpace(Space.xs),
        AppButton(
          label: l.x13Cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
