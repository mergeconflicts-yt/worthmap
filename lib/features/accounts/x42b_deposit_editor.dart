// X42b (SPEC 6.6, 9.2; SCREENS X42bAddDeposit): the term deposit form.
//
// Amount first, then the interest rule, then the projection. The preview uses
// the P4-01 projection, so the form shows the number the account detail will
// show. The screen is presentation only: it reads one controller, calls its
// setters, and returns the saved account to the caller. It writes nothing
// before Save (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../domain/values/value_projection.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_date_sheet.dart';
import 'account_models.dart';
import 'deposit_setup_controller.dart';

class X42bDepositEditor extends StatefulWidget {
  const X42bDepositEditor({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.today,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final DepositGateway gateway;

  /// Close (X): writes nothing.
  final VoidCallback onClose;

  /// Save success: returns the new account to the caller, selected.
  final ValueChanged<AccountSummary> onSaved;

  /// The account currency default (the main currency).
  final String currencyCode;

  /// The local date for the default start and the preview.
  final LocalDate? today;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final DepositSetupController? controller;

  @override
  State<X42bDepositEditor> createState() => _X42bDepositEditorState();
}

class _X42bDepositEditorState extends State<X42bDepositEditor> {
  late final LocalDate _today = widget.today ?? _localToday();
  late final DepositSetupController _controller = widget.controller ??
      DepositSetupController(
        gateway: widget.gateway,
        today: _today,
        currencyCode: widget.currencyCode,
      );
  late final TextEditingController _nameField =
      TextEditingController(text: _controller.name);
  late final TextEditingController _rateField =
      TextEditingController(text: _controller.rateText);

  @override
  void dispose() {
    _nameField.dispose();
    _rateField.dispose();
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
        final preview = _controller.preview;
        return FormScreen(
          close: AppIconButton(
            icon: AppIcons.close,
            variant: AppIconButtonVariant.onPage,
            semanticLabel: l.accountClose,
            onPressed: widget.onClose,
          ),
          primaryAction: AppButton(
            label: l.depositSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.depositKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.depositKicker,
            ),
            Text(l.depositTitle, style: AppText.titleScreen),
            _amountBlock(context, l),
            _ruleBlock(context, l),
            if (preview.valueToday != null) _previewBlock(context, l),
            if (_controller.status == DepositSetupStatus.failed)
              Text(
                _controller.errorCode == AccountsErrorCode.notWired
                    ? l.accountUnavailable
                    : l.accountSaveFailed,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
          ],
        );
      },
    );
  }

  Widget _amountBlock(BuildContext context, AppLocalizations l) {
    final amount = _controller.principal;
    return GlassCard(
      title: l.depositAmountLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AmountInput(
            value: amount == null ? null : ValueSpec.real(amount),
            emptyText: l.accountBalanceMissing,
            emptySemanticLabel: l.depositAmountMissingSpoken,
          ),
          const VSpace(Space.s),
          Keypad(
            onDigit: _controller.pressKey,
            onDelete: _controller.deleteKey,
            deleteLabel: l.accountDelete,
            decimalLabel: l.accountDecimal,
          ),
        ],
      ),
    );
  }

  Widget _ruleBlock(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.depositDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.depositNameSemantic,
            hint: l.depositNameHint,
            controller: _nameField,
            textInputAction: TextInputAction.next,
            onChanged: _controller.setName,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.depositRateLabel,
            semanticLabel: l.depositRateSemantic,
            hint: l.depositRateHint,
            helper: _controller.rateInvalid
                ? l.depositRateInvalid
                : l.depositRateHelper,
            controller: _rateField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onChanged: _controller.setRate,
          ),
          const VSpace(Space.l),
          Text(
            l.depositInterestLabel,
            style: AppText.captionStrong.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xs),
          ChipRow(
            items: <ChipItem>[
              _compoundingChip(
                l,
                l.depositInterestMonthly,
                Compounding.monthly,
              ),
              _compoundingChip(
                l,
                l.depositInterestQuarterly,
                Compounding.quarterly,
              ),
              _compoundingChip(
                l,
                l.depositInterestYearly,
                Compounding.yearly,
              ),
              _compoundingChip(
                l,
                l.depositInterestAtMaturity,
                Compounding.simple,
              ),
            ],
          ),
          const VSpace(Space.l),
          Align(
            alignment: Alignment.centerLeft,
            child: PillPicker(
              label: _controller.currencyCode,
              semanticLabel: l.accountCurrencySemantic(
                _controller.currencyCode,
              ),
              onPressed: () => _chooseCurrency(context),
            ),
          ),
          _startRow(context, l),
          _maturityRow(context, l),
          ToggleRow(
            name: l.depositRenewsLabel,
            description: _controller.renewsAutomatically
                ? l.depositRenewsOn
                : l.depositRenewsOff,
            value: _controller.renewsAutomatically,
            semanticLabel: l.depositRenewsLabel,
            onChanged: _controller.setRenewsAutomatically,
          ),
          const VSpace(Space.s),
          SelectRow(
            name: l.accountCashToggle,
            line: l.depositCashLocked,
            chevron: false,
          ),
          ToggleRow(
            name: l.accountNetWorthToggle,
            description: _controller.includeInNetWorth
                ? l.accountNetWorthOn
                : l.accountNetWorthOff,
            value: _controller.includeInNetWorth,
            semanticLabel: l.accountNetWorthToggle,
            onChanged: _controller.setIncludeInNetWorth,
          ),
        ],
      ),
    );
  }

  ChipItem _compoundingChip(
    AppLocalizations l,
    String label,
    Compounding value,
  ) {
    return ChipItem(
      label: label,
      semanticLabel: l.depositInterestSemantic(label),
      variant: ChipVariant.choice,
      selected: _controller.compounding == value,
      onPressed: () => _controller.setCompounding(value),
    );
  }

  Widget _startRow(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    return SelectRow(
      name: l.depositStartLabel,
      semanticLabel: l.depositStartSpoken,
      trailing: DateText(
        _controller.start,
        style: DateStyle.monthYear,
        styleText: AppText.numberXS.copyWith(color: tokens.textPrimary),
      ),
      onTap: () async {
        final selected = await showAccountDateSheet(
          context,
          initial: _controller.start,
          title: l.depositStartTitle,
          semanticLabel: l.depositStartSpoken,
        );
        if (selected != null) {
          _controller.setStart(selected);
        }
      },
    );
  }

  Widget _maturityRow(BuildContext context, AppLocalizations l) {
    final maturity = _controller.maturity;
    return SelectRow(
      name: l.depositMaturityLabel,
      line: _controller.maturityInvalid
          ? l.depositMaturityInvalid
          : l.depositMaturityHelper,
      semanticLabel: l.depositMaturitySpoken,
      value: maturity == null
          ? l.depositMaturityNotSet
          : formatDate(maturity, DateStyle.monthYear),
      stackValue: true,
      onTap: () async {
        final selected = await showAccountDateSheet(
          context,
          initial: maturity ?? _defaultMaturity(_controller.start),
          title: l.depositMaturityTitle,
          semanticLabel: l.depositMaturitySpoken,
        );
        if (selected != null) {
          _controller.setMaturity(selected);
        }
      },
    );
  }

  Widget _previewBlock(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    final preview = _controller.preview;
    final maturity = _controller.maturity;
    return GlassCard(
      title: l.depositPreviewTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _previewRow(
            context,
            l.depositPreviewValue,
            preview.valueToday,
          ),
          _previewRow(
            context,
            l.depositPreviewInterest,
            preview.interestSoFar,
            gain: true,
          ),
          _previewRow(
            context,
            l.depositPreviewAtMaturity,
            preview.atMaturity,
            line: maturity == null
                ? null
                : formatDate(maturity, DateStyle.monthYear),
          ),
          const VSpace(Space.s),
          Text(
            l.depositPreviewHelper,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _previewRow(
    BuildContext context,
    String label,
    Money? amount, {
    String? line,
    bool gain = false,
  }) {
    final l = AppLocalizations.of(context);
    final presentation = formatValueState(
      amount == null
          ? ValueSpec.missing(l.depositPreviewMissing)
          : ValueSpec.estimated(amount, l.wealthEstimated),
      sign: gain ? SignStyle.always : SignStyle.negativeOnly,
    );
    return SelectRow(
      name: label,
      line: line,
      value: presentation.text,
      chevron: false,
      stackValue: true,
    );
  }

  Future<void> _chooseCurrency(BuildContext context) async {
    final selected = await showAccountCurrencySheet(
      context,
      current: _controller.currencyCode,
    );
    if (selected != null) {
      _controller.setCurrency(selected);
    }
  }

  Future<void> _save() async {
    final account = await _controller.save();
    if (account != null) {
      widget.onSaved(account);
    }
  }
}

/// The sheet default for a new term: one year from the start date. The user
/// changes it before Save; the value is a starting point, not a term rule.
LocalDate _defaultMaturity(LocalDate start) {
  final year = start.year + 1;
  final lastDay = LocalDate.daysInMonth(year, start.month);
  return LocalDate(
    year,
    start.month,
    start.day > lastDay ? lastDay : start.day,
  );
}

/// The local calendar date from the wall clock. The controller receives it,
/// so the domain and the tests never read a clock directly (AGENTS 6.3).
LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
