// X41e (SPEC 6.6; SCREENS X41e; flow F10): one vehicle.
//
// The value with its "Est." label, the estimate chart (a solid valuation dot
// and a dashed rule line), the value facts and the rule. Update value opens
// X41b and restarts the estimate (F10-C).
//
// The "Value and loan" card shows the loan part as Missing: no source joins a
// car to a loan (DECISIONS `X41E-LOAN-LINK`).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_detail_models.dart';
import 'account_models.dart';
import 'vehicle_detail_controller.dart';
import 'x41b_update_value_sheet.dart';

class X41eCar extends StatefulWidget {
  const X41eCar({
    required this.gateway,
    required this.accountId,
    required this.onBack,
    this.controller,
    super.key,
  });

  final AccountDetailGateway gateway;
  final String accountId;
  final VoidCallback onBack;

  /// Test and golden seam: a prepared controller. The caller owns it.
  final VehicleDetailController? controller;

  @override
  State<X41eCar> createState() => _X41eCarState();
}

class _X41eCarState extends State<X41eCar> {
  late final VehicleDetailController _controller = widget.controller ??
      VehicleDetailController(
        gateway: widget.gateway,
        accountId: widget.accountId,
      );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, _) {
        final view = _controller.view;
        if (view == null) {
          return DetailScreen(
            header: ScreenHeader(
              leading: AppIconButton(
                icon: AppIcons.back,
                semanticLabel: l.paymentsBack,
                onPressed: widget.onBack,
              ),
              title: l.x41eTitle,
            ),
            children: <Widget>[
              Text(
                _controller.status == VehicleDetailStatus.loading
                    ? l.x41Loading
                    : l.x41Unavailable,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ],
          );
        }
        final currency = Currency.of(view.currencyCode);
        final value = Money.fromMinor(view.valueMinor, currency);
        final rate = view.annualRateText;
        return DetailScreen(
          header: ScreenHeader(
            leading: AppIconButton(
              icon: AppIcons.back,
              semanticLabel: l.paymentsBack,
              onPressed: widget.onBack,
            ),
            title: view.name,
            dateLine: l.x41eSubline(view.currencyCode),
          ),
          children: <Widget>[
            ObHero(
              kicker: l.x41eKicker.toUpperCase(),
              value: ValueSpec.real(value),
              variant: ObHeroVariant.detail,
              sideFigures: <HeroSideFigure>[
                if (rate != null)
                  HeroSideFigure(
                    value: Text(
                      l.wealthEstimated,
                      style: AppText.labelCaps.copyWith(
                        color: tokens.role(context.section).text,
                      ),
                    ),
                    period: l.x41eRateLine(_percent(rate)),
                  ),
              ],
            ),
            if (view.hasEstimate) _chart(context, l, view, currency),
            _facts(context, l, view, currency),
            _rule(context, l, view, currency),
            if (_controller.errorCode != null)
              Text(
                _controller.errorCode == AccountsErrorCode.notWired
                    ? l.x41Unavailable
                    : l.x41SaveFailed,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
          ],
        );
      },
    );
  }

  Widget _chart(
    BuildContext context,
    AppLocalizations l,
    VehicleDetailView view,
    Currency currency,
  ) {
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x41eCardTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AreaLineChart(
            title: l.x41eChartSpoken(
              _money(view.valueMinor, currency),
              _money(view.anchorValueMinor, currency),
              formatDate(view.anchorDate, DateStyle.short),
            ),
            variant: LineChartVariant.line,
            height: 120,
            points: <LinePoint>[
              LinePoint(
                label: formatDate(view.anchorDate, DateStyle.short),
                amount: Money.fromMinor(view.anchorValueMinor, currency),
                marker: true,
              ),
              LinePoint(
                label: l.x41cToday,
                amount: Money.fromMinor(view.valueMinor, currency),
                dashed: true,
              ),
            ],
          ),
          const VSpace(Space.xs),
          Text(
            l.x41eChartCaption,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _facts(
    BuildContext context,
    AppLocalizations l,
    VehicleDetailView view,
    Currency currency,
  ) {
    final rate = view.annualRateText;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x41eValue,
            line: rate == null
                ? l.x41eValuationLine(
                    formatDate(view.anchorDate, DateStyle.monthYear),
                  )
                : '${l.wealthEstimated} · ${l.x41eRateLine(_percent(rate))}',
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.real(Money.fromMinor(view.valueMinor, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          SelectRow(
            name: l.x41eLoanLeft,
            line: l.x41eNoLoan,
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.missing(l.accountBalanceMissing),
              style: AppText.numberXS,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rule(
    BuildContext context,
    AppLocalizations l,
    VehicleDetailView view,
    Currency currency,
  ) {
    final tokens = context.tokens;
    final rate = view.annualRateText;
    return GlassCard(
      title: l.x41cRuleTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (rate == null)
            Text(
              l.x41eNoRule,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            )
          else
            SelectRow(
              name: l.x41eDepreciation,
              chevron: false,
              stackValue: true,
              trailing: Text(
                l.x41eRateLine(_percent(rate)),
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
          SelectRow(
            name: l.x41UpdateValue,
            line: l.x41eUpdateValueLine,
            semanticLabel: l.x41UpdateValue,
            onTap: () => _updateValue(view),
          ),
        ],
      ),
    );
  }

  Future<void> _updateValue(VehicleDetailView view) async {
    final currency = Currency.of(view.currencyCode);
    final result = await showX41bUpdateValue(
      context,
      value: Money.fromMinor(view.valueMinor, currency),
      date: view.anchorDate,
      currencyCode: view.currencyCode,
    );
    if (result == null) {
      return;
    }
    await _controller.setValue(
      valueMinor: result.value.minor,
      date: result.date,
    );
  }

  String _money(int minor, Currency currency) => formatValueState(
        ValueSpec.real(Money.fromMinor(minor, currency)),
        trimZeroFraction: true,
      ).text;

  /// The loss as a percent (the minus is in the l10n line, DESIGN 4).
  String _percent(String rateText) {
    final fraction = Decimal.parse(rateText);
    return formatPercent(Percent.fromFraction(fraction), decimals: 1)
        .replaceFirst('.0%', '%');
  }
}
