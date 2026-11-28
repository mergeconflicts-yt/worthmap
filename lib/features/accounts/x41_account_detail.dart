// X41 (SPEC 6.6; SCREENS X41AccountDetail; flow F10): one account.
//
// The value, the recorded balances of the last 30 days, the two switches and
// the newest postings. Update value opens X41b and restarts the estimate
// (F10-C). Payments due and the last statement wait for the expected reads and
// the import path (P4-20, P3).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_detail_controller.dart';
import 'account_detail_models.dart';
import 'account_models.dart';
import 'x41b_update_value_sheet.dart';

class X41AccountDetail extends StatefulWidget {
  const X41AccountDetail({
    required this.gateway,
    required this.accountId,
    required this.onBack,
    this.onOpenPayment,
    this.onOpenAllPayments,
    this.today,
    this.controller,
    super.key,
  });

  final AccountDetailGateway gateway;
  final String accountId;
  final VoidCallback onBack;
  final ValueChanged<String>? onOpenPayment;
  final VoidCallback? onOpenAllPayments;

  /// The read date. The app passes the local today.
  final LocalDate? today;

  /// Test and golden seam: a prepared controller. The caller owns it.
  final AccountDetailController? controller;

  @override
  State<X41AccountDetail> createState() => _X41AccountDetailState();
}

class _X41AccountDetailState extends State<X41AccountDetail> {
  late final AccountDetailController _controller = widget.controller ??
      AccountDetailController(
        gateway: widget.gateway,
        accountId: widget.accountId,
        today: widget.today ?? _localToday(),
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
    final role = tokens.role(context.section);
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, _) {
        final view = _controller.view;
        if (_controller.status == AccountDetailStatus.loading) {
          return DetailScreen(
            header: ScreenHeader(
              leading: AppIconButton(
                icon: AppIcons.back,
                semanticLabel: l.paymentsBack,
                onPressed: widget.onBack,
              ),
              title: l.x41Title,
            ),
            children: <Widget>[
              Text(
                l.x41Loading,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ],
          );
        }
        if (view == null) {
          return DetailScreen(
            header: ScreenHeader(
              leading: AppIconButton(
                icon: AppIcons.back,
                semanticLabel: l.paymentsBack,
                onPressed: widget.onBack,
              ),
              title: l.x41Title,
            ),
            children: <Widget>[
              Text(
                l.x41Unavailable,
                style: AppText.body.copyWith(color: tokens.textSecondary),
              ),
            ],
          );
        }
        final currency = Currency.of(view.currencyCode);
        final value = view.valueMinor == null
            ? null
            : Money.fromMinor(view.valueMinor!, currency);
        final owed =
            view.kind.isLiability ? (value == null ? null : -value) : value;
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
              kicker: _kicker(l, view),
              value: owed == null
                  ? ValueSpec.missing(l.wealthMissing)
                  : ValueSpec.real(owed),
              variant: ObHeroVariant.detail,
              sideFigures: <HeroSideFigure>[
                if (view.estimated)
                  HeroSideFigure(
                    value: Text(
                      l.wealthEstimated,
                      style: AppText.labelCaps.copyWith(color: role.text),
                    ),
                    period: _dateLine(l, view),
                  ),
              ],
            ),
            _chart(context, l, view, currency),
            GlassCard(
              title: l.x41SwitchesTitle,
              child: Column(
                children: <Widget>[
                  ToggleRow(
                    name: l.accountCashToggle,
                    description:
                        view.countsAsCash ? l.accountCashOn : l.accountCashOff,
                    value: view.countsAsCash,
                    semanticLabel: l.accountCashToggle,
                    onChanged: _controller.setCountsAsCash,
                  ),
                  ToggleRow(
                    name: l.accountNetWorthToggle,
                    description: view.includeInNetWorth
                        ? l.accountNetWorthOn
                        : l.accountNetWorthOff,
                    value: view.includeInNetWorth,
                    semanticLabel: l.accountNetWorthToggle,
                    onChanged: _controller.setIncludeInNetWorth,
                  ),
                ],
              ),
            ),
            _recent(context, l, view),
            SelectRow(
              name: l.x41UpdateValue,
              line: l.x41UpdateValueLine,
              semanticLabel: l.x41UpdateValue,
              onTap: () => _updateValue(view),
            ),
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
    AccountDetailView view,
    Currency currency,
  ) {
    final points = <LinePoint>[
      for (final point in view.series)
        LinePoint(
          label: formatDate(point.date, DateStyle.short),
          amount: Money.fromMinor(point.amountMinor, currency),
        ),
    ];
    final first = points.isEmpty ? null : points.first;
    final last = points.isEmpty ? null : points.last;
    return GlassCard(
      variant: GlassCardVariant.stage,
      title: l.x41Last30Days,
      child: AreaLineChart(
        title: first == null || last == null
            ? l.x41ChartEmpty
            : l.x41ChartSpoken(
                points.length,
                _money(l, first.amount!),
                formatDate(view.series.first.date, DateStyle.short),
                _money(l, last.amount!),
                formatDate(view.series.last.date, DateStyle.short),
              ),
        points: points,
        emptyLabel: l.x41ChartEmpty,
      ),
    );
  }

  Widget _recent(
    BuildContext context,
    AppLocalizations l,
    AccountDetailView view,
  ) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.x41Recent,
      variant: GlassCardVariant.list,
      child: Column(
        children: <Widget>[
          if (view.recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                l.x41RecentNone,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            )
          else
            for (final row in view.recent)
              SelectRow(
                name: row.merchantName ??
                    row.categoryName ??
                    _kindName(l, row.kind),
                line: formatDate(row.date, DateStyle.short),
                trailing: MoneyText(
                  ValueSpec.real(
                    Money.fromMinor(
                      row.amountMinor,
                      Currency.of(row.currencyCode),
                    ),
                  ),
                  sign: SignStyle.always,
                  trimZeroFraction: false,
                  style: AppText.numberXS,
                ),
                semanticLabel: '${row.merchantName ?? _kindName(l, row.kind)}, '
                    '${formatDate(row.date, DateStyle.short)}',
                onTap: widget.onOpenPayment == null
                    ? null
                    : () => widget.onOpenPayment!(row.id),
              ),
          if (widget.onOpenAllPayments != null) ...<Widget>[
            const VSpace(Space.s),
            AppButton(
              label: l.x41AllPayments,
              variant: AppButtonVariant.ghost,
              onPressed: widget.onOpenAllPayments,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _updateValue(AccountDetailView view) async {
    final currency = Currency.of(view.currencyCode);
    final result = await showX41bUpdateValue(
      context,
      value: view.valueMinor == null
          ? null
          : Money.fromMinor(
              view.kind.isLiability ? -view.valueMinor! : view.valueMinor!,
              currency,
            ),
      date: view.valueDate ?? _localToday(),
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

  String _money(AppLocalizations l, Money amount) =>
      formatValueState(ValueSpec.real(amount)).text;

  String _dateLine(AppLocalizations l, AccountDetailView view) {
    final date = view.valueDate;
    if (date == null) {
      return '';
    }
    return l.x41Since(formatDate(date, DateStyle.short));
  }

  String _kicker(AppLocalizations l, AccountDetailView view) {
    final type = _typeName(l, view.kind);
    final bank = view.institution;
    return bank == null
        ? type.toUpperCase()
        : '${type.toUpperCase()} · ${bank.toUpperCase()}';
  }

  static String _typeName(AppLocalizations l, AccountKind kind) =>
      switch (kind) {
        AccountKind.bank => l.accountTypeBank,
        AccountKind.cash => l.accountTypeCash,
        AccountKind.card => l.accountTypeCard,
        AccountKind.brokerage => l.x41TypeBrokerage,
        AccountKind.pension => l.accountTypePension,
        AccountKind.deposit => l.accountTypeDeposit,
        AccountKind.property => l.accountTypeProperty,
        AccountKind.vehicle => l.accountTypeVehicle,
        AccountKind.preciousMetal => l.x41TypePreciousMetal,
        AccountKind.loan => l.accountTypeLoan,
        AccountKind.moneyLent => l.accountTypeMoneyLent,
        AccountKind.moneyBorrowed => l.accountTypeMoneyBorrowed,
        AccountKind.other => l.accountTypeOther,
      };

  static String _kindName(AppLocalizations l, String kind) => switch (kind) {
        'income' => l.x41MoneyIn,
        'transfer' => l.x41Transfer,
        _ => l.x41MoneyOut,
      };
}

/// The local calendar date from the wall clock (AGENTS 6.3: only the widget
/// boundary reads it).
LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
