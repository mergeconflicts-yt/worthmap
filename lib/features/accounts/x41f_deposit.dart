// X41f (SPEC 6.6; SCREENS X41f; flow F10): one term deposit.
//
// The estimated value, the term bar from the start to the maturity, the parts
// (put in, interest so far, at maturity) and the rule. Update value opens X41b
// and restarts the estimate (F10-C). The value stops at maturity (P4-01).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../design/design.dart';
import '../../domain/periods/period_math.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_detail_models.dart';
import 'account_models.dart';
import 'deposit_detail_controller.dart';
import 'x41b_update_value_sheet.dart';

class X41fDeposit extends StatefulWidget {
  const X41fDeposit({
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
  final DepositDetailController? controller;

  @override
  State<X41fDeposit> createState() => _X41fDepositState();
}

class _X41fDepositState extends State<X41fDeposit> {
  late final DepositDetailController _controller = widget.controller ??
      DepositDetailController(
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
              title: l.x41fTitle,
            ),
            children: <Widget>[
              Text(
                _controller.status == DepositDetailStatus.loading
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
            dateLine: [
              if (view.institution != null) view.institution!,
              view.currencyCode,
            ].join(' · '),
          ),
          children: <Widget>[
            ObHero(
              kicker: view.institution == null
                  ? l.x41fKicker.toUpperCase()
                  : '${l.x41fKicker.toUpperCase()} · '
                      '${view.institution!.toUpperCase()}',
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
                    period: l.x41fRateLine(_percent(rate)),
                  ),
              ],
            ),
            if (view.hasRule) _termCard(context, l, view, currency),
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

  Widget _termCard(
    BuildContext context,
    AppLocalizations l,
    DepositDetailView view,
    Currency currency,
  ) {
    final tokens = context.tokens;
    final start = view.start!;
    final maturity = view.maturity!;
    final months = _wholeMonths(start, maturity);
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x41fTermTitle,
      meta: months == null
          ? l.x41fMetaDays(view.termDays)
          : l.x41fMetaMonths(months),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CapsuleMeter(
            value: view.daysPassed,
            limit: view.termDays,
            spokenLabel: l.x41fTermSpoken(
              formatDate(start, DateStyle.short),
              formatDate(maturity, DateStyle.short),
              view.daysPassed,
              view.termDays,
            ),
          ),
          const VSpace(Space.m),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${formatDate(start, DateStyle.short)} · '
                  '${_money(view.principalMinor, currency)}',
                  style: AppText.caption.copyWith(color: tokens.textSecondary),
                ),
              ),
              Text(
                '${formatDate(maturity, DateStyle.short)} · '
                '${_money(view.maturityValueMinor ?? view.valueMinor, currency)}',
                style: AppText.caption.copyWith(color: tokens.textSecondary),
                textAlign: TextAlign.end,
              ),
            ],
          ),
          const VSpace(Space.xs),
          Text(
            l.x41fTodayValue(_money(view.valueMinor, currency)),
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _facts(
    BuildContext context,
    AppLocalizations l,
    DepositDetailView view,
    Currency currency,
  ) {
    final interest = view.interestMinor;
    final rate = view.annualRateText;
    return GlassCard(
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          SelectRow(
            name: l.x41fPutIn,
            line: view.start == null
                ? null
                : formatDate(view.start!, DateStyle.short),
            chevron: false,
            stackValue: true,
            trailing: MoneyText(
              ValueSpec.real(Money.fromMinor(view.principalMinor, currency)),
              trimZeroFraction: true,
              style: AppText.numberXS,
            ),
          ),
          if (interest != null)
            SelectRow(
              name: l.x41fInterestSoFar,
              line: rate == null
                  ? l.wealthEstimated
                  : '${l.wealthEstimated} · ${l.x41fRateLine(_percent(rate))}',
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(Money.fromMinor(interest, currency)),
                sign: SignStyle.always,
                trimZeroFraction: true,
                style: AppText.numberXS,
              ),
            ),
          if (view.maturity != null && view.maturityValueMinor != null)
            SelectRow(
              name: l.x41fAtMaturity,
              line: _atMaturityLine(l, view),
              chevron: false,
              stackValue: true,
              trailing: MoneyText(
                ValueSpec.real(
                  Money.fromMinor(view.maturityValueMinor!, currency),
                ),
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
    DepositDetailView view,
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
              l.x41fNoRule,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
            )
          else ...<Widget>[
            SelectRow(
              name: l.x41fRate,
              line: l.x41fFixed,
              chevron: false,
              stackValue: true,
              trailing: Text(
                l.x41fRateLine(_percent(rate)),
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ),
            if (view.maturity != null)
              SelectRow(
                name: l.x41fMatures,
                chevron: false,
                stackValue: true,
                trailing: Text(
                  formatDate(view.maturity!, DateStyle.monthYear),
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

  String? _atMaturityLine(AppLocalizations l, DepositDetailView view) {
    final maturity = view.maturity;
    if (maturity == null) {
      return null;
    }
    final days = view.termDays - view.daysPassed;
    return '${formatDate(maturity, DateStyle.short)} · '
        '${l.x41fInDays(days < 0 ? 0 : days)}';
  }

  Future<void> _updateValue(DepositDetailView view) async {
    final currency = Currency.of(view.currencyCode);
    final result = await showX41bUpdateValue(
      context,
      value: Money.fromMinor(view.valueMinor, currency),
      date: view.start ?? view.maturity ?? _localToday(),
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

  /// The whole months of the term, or null when the dates are not whole.
  int? _wholeMonths(LocalDate start, LocalDate maturity) {
    final months =
        (maturity.year - start.year) * 12 + maturity.month - start.month;
    if (months <= 0) {
      return null;
    }
    return addMonths(start, months).compareTo(maturity) == 0 ? months : null;
  }
}

/// The local calendar date from the wall clock (AGENTS 6.3: only the widget
/// boundary reads it).
LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
