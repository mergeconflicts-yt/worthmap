// X41c (SPEC 6.6; SCREENS X41c; flow F10): one retirement account.
//
// The value with its "Est." label, the estimate chart (a solid statement dot
// and a dashed rule line), the parts that add up to the change and the rule.
// Update value opens X41b and restarts the estimate (F10-C). Retirement
// subtypes (401(k), IRA, EPF and the rest) wait for SPEC-SYNC-001.
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_detail_models.dart';
import 'account_models.dart';
import 'retirement_detail_controller.dart';
import 'x41b_update_value_sheet.dart';

class X41cRetirement extends StatefulWidget {
  const X41cRetirement({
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
  final RetirementDetailController? controller;

  @override
  State<X41cRetirement> createState() => _X41cRetirementState();
}

class _X41cRetirementState extends State<X41cRetirement> {
  late final RetirementDetailController _controller = widget.controller ??
      RetirementDetailController(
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
              title: l.x41cTitle,
            ),
            children: <Widget>[
              Text(
                _controller.status == RetirementDetailStatus.loading
                    ? l.x41Loading
                    : l.x41Unavailable,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ],
          );
        }
        final currency = Currency.of(view.currencyCode);
        final value = view.valueMinor == null
            ? null
            : Money.fromMinor(view.valueMinor!, currency);
        return DetailScreen(
          header: ScreenHeader(
            leading: AppIconButton(
              icon: AppIcons.back,
              semanticLabel: l.paymentsBack,
              onPressed: widget.onBack,
            ),
            title: view.name,
            dateLine: [
              if (view.institution != null) view.institution!,
              view.currencyCode,
            ].join(' · '),
          ),
          children: <Widget>[
            ObHero(
              kicker: l.x41cKicker.toUpperCase(),
              value: value == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(value),
              variant: ObHeroVariant.detail,
              sideFigures: <HeroSideFigure>[
                if (view.hasEstimate)
                  HeroSideFigure(
                    value: Text(
                      l.wealthEstimated,
                      style: AppText.labelCaps.copyWith(
                        color: tokens.role(context.section).text,
                      ),
                    ),
                    period: l.x41Since(
                      formatDate(view.statementDate, DateStyle.short),
                    ),
                  ),
              ],
            ),
            _accountsCard(context, l, view),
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

  Widget _accountsCard(
    BuildContext context,
    AppLocalizations l,
    RetirementDetailView view,
  ) {
    return GlassCard(
      title: l.x41cAccountsTitle,
      meta: '1',
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: view.name,
            line: view.hasEstimate
                ? l.x41cStatementLine(
                    formatDate(view.statementDate, DateStyle.short),
                  )
                : l.x41cRealLine(
                    formatDate(view.statementDate, DateStyle.short),
                  ),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.real(
                Money.fromMinor(
                  view.valueMinor ?? view.statementValueMinor,
                  Currency.of(view.currencyCode),
                ),
              ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chart(
    BuildContext context,
    AppLocalizations l,
    RetirementDetailView view,
    Currency currency,
  ) {
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x41cChartTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AreaLineChart(
            title: l.x41cChartSpoken(
              _money(view.statementValueMinor, currency),
              formatDate(view.statementDate, DateStyle.short),
              _money(view.valueMinor ?? view.statementValueMinor, currency),
            ),
            variant: LineChartVariant.line,
            height: 120,
            points: <LinePoint>[
              LinePoint(
                label: formatDate(view.statementDate, DateStyle.short),
                amount: Money.fromMinor(
                  view.statementValueMinor,
                  currency,
                ),
                marker: true,
              ),
              LinePoint(
                label: l.x41cToday,
                amount: Money.fromMinor(
                  view.valueMinor ?? view.statementValueMinor,
                  currency,
                ),
                dashed: true,
              ),
            ],
          ),
          const VSpace(Space.xs),
          Text(
            l.x41cCaption,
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
    RetirementDetailView view,
    Currency currency,
  ) {
    final contributed = view.contributedMinor;
    final grown = view.grownMinor;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x41cLastStatement,
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.real(
                Money.fromMinor(view.statementValueMinor, currency),
              ),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (contributed != null)
            SelectRow(
              name: l.x41cAdded,
              line: l.wealthEstimated,
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(Money.fromMinor(contributed, currency)),
                sign: SignStyle.always,
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          if (grown != null)
            SelectRow(
              name: l.x41cGrowth,
              line: l.wealthEstimated,
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(Money.fromMinor(grown, currency)),
                sign: SignStyle.always,
                trimZeroFraction: true,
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
    RetirementDetailView view,
    Currency currency,
  ) {
    final tokens = context.tokens;
    final monthly = view.monthlyContributionMinor;
    final rate = view.annualRateText;
    return GlassCard(
      title: l.x41cRuleTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (monthly == null || rate == null)
            Text(
              l.x41cNoRule,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            )
          else ...<Widget>[
            SelectRow(
              name: l.x41cContribution,
              chevron: false,
              stackValue: true,
              trailing: Text(
                l.x41cPerMonth(_money(monthly, currency)),
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
            SelectRow(
              name: l.x41cGrowth,
              chevron: false,
              stackValue: true,
              trailing: Text(
                l.x41cPerYear(_percent(rate)),
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
          ],
          SelectRow(
            name: l.x41UpdateValue,
            line: l.x41UpdateValueLine,
            semanticLabel: l.x41UpdateValue,
            onTap: () => _updateValue(view),
          ),
        ],
      ),
    );
  }

  Future<void> _updateValue(RetirementDetailView view) async {
    final currency = Currency.of(view.currencyCode);
    final result = await showX41bUpdateValue(
      context,
      value: view.valueMinor == null
          ? null
          : Money.fromMinor(view.valueMinor!, currency),
      date: view.statementDate,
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

  String _percent(String rateText) {
    final fraction = Decimal.parse(rateText);
    return formatPercent(Percent.fromFraction(fraction), decimals: 1)
        .replaceFirst('.0%', '%');
  }
}
