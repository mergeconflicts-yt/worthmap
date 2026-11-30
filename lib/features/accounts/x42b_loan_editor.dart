// X42b (SPEC 6.6, 9.2; SCREENS X47): the loan form.
//
// The amount left first, then the EMI, rate and rate type that make the
// repayment facts. The screen writes nothing before Save (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_date_sheet.dart';
import 'account_models.dart';
import 'account_picker_sheet.dart';
import 'loan_setup_controller.dart';

class X42bLoanEditor extends StatefulWidget {
  const X42bLoanEditor({
    required this.gateway,
    required this.accounts,
    required this.onClose,
    required this.onSaved,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final LoanGateway gateway;

  /// The read port for the paying-account picker.
  final AccountsGateway accounts;

  final VoidCallback onClose;
  final ValueChanged<AccountSummary> onSaved;

  /// The account currency default (the main currency).
  final String currencyCode;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final LoanSetupController? controller;

  @override
  State<X42bLoanEditor> createState() => _X42bLoanEditorState();
}

class _X42bLoanEditorState extends State<X42bLoanEditor> {
  late final LoanSetupController _controller = widget.controller ??
      LoanSetupController(
        gateway: widget.gateway,
        currencyCode: widget.currencyCode,
      );
  late final TextEditingController _nameField =
      TextEditingController(text: _controller.name);
  late final TextEditingController _emiField =
      TextEditingController(text: _controller.emiText);
  late final TextEditingController _rateField =
      TextEditingController(text: _controller.rateText);
  late final TextEditingController _emiDayField =
      TextEditingController(text: _controller.emiDayText);
  late final TextEditingController _originalField =
      TextEditingController(text: _controller.originalText);
  late final TextEditingController _lenderField =
      TextEditingController(text: _controller.lender);
  String? _payingName;

  @override
  void dispose() {
    _nameField.dispose();
    _emiField.dispose();
    _rateField.dispose();
    _emiDayField.dispose();
    _originalField.dispose();
    _lenderField.dispose();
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
        final left = _controller.amountLeft;
        return FormScreen(
          close: AppIconButton(
            icon: AppIcons.close,
            variant: AppIconButtonVariant.onPage,
            semanticLabel: l.accountClose,
            onPressed: widget.onClose,
          ),
          primaryAction: AppButton(
            label: l.loanSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.loanKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.loanKicker,
            ),
            Text(l.loanTitle, style: AppText.titleScreen),
            GlassCard(
              title: l.loanAmountLeftLabel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AmountInput(
                    value: left == null ? null : ValueSpec.real(left),
                    emptyText: l.accountBalanceMissing,
                    emptySemanticLabel: l.loanAmountLeftMissingSpoken,
                  ),
                  if (left != null) ...<Widget>[
                    const VSpace(Space.xs),
                    MoneyText(
                      ValueSpec.real(left),
                      prefix: '${l.accountOwes} ',
                      style: AppText.numberM.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                  const VSpace(Space.s),
                  Keypad(
                    onDigit: _controller.pressKey,
                    onDelete: _controller.deleteKey,
                    deleteLabel: l.accountDelete,
                    decimalLabel: l.accountDecimal,
                  ),
                ],
              ),
            ),
            _detailsBlock(context, l),
            if (_controller.status == LoanSetupStatus.failed)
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

  Widget _detailsBlock(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.loanDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.loanNameSemantic,
            hint: l.loanNameHint,
            controller: _nameField,
            textInputAction: TextInputAction.next,
            onChanged: _controller.setName,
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
          const VSpace(Space.l),
          AppField(
            label: l.loanEmiLabel,
            semanticLabel: l.loanEmiSemantic,
            hint: l.loanAmountHint,
            helper: _controller.emiInvalid
                ? l.loanAmountInvalid
                : l.loanAmountHelper(_controller.currencyCode),
            controller: _emiField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setEmi,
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
            onChanged: _controller.setRate,
          ),
          const VSpace(Space.l),
          Text(
            l.loanRateTypeLabel,
            style: AppText.captionStrong.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xs),
          ChipRow(
            items: <ChipItem>[
              _rateTypeChip(l, l.loanRateFixed, LoanRateType.fixed),
              _rateTypeChip(l, l.loanRateFloating, LoanRateType.floating),
            ],
          ),
          const VSpace(Space.l),
          AppField(
            label: l.loanEmiDayLabel,
            semanticLabel: l.loanEmiDaySemantic,
            hint: l.cardDayHint,
            helper: _controller.emiDayInvalid ? l.cardDayInvalid : null,
            controller: _emiDayField,
            keyboardType: TextInputType.number,
            onChanged: _controller.setEmiDay,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.loanOriginalLabel,
            semanticLabel: l.loanOriginalSemantic,
            hint: l.loanAmountHint,
            helper: _controller.originalInvalid
                ? l.loanAmountInvalid
                : l.loanOriginalHelper(_controller.currencyCode),
            controller: _originalField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setOriginal,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.loanLenderLabel,
            semanticLabel: l.loanLenderSemantic,
            hint: l.loanLenderHint,
            controller: _lenderField,
            textInputAction: TextInputAction.next,
            onChanged: _controller.setLender,
          ),
          _endDateRow(context, l),
          _payingAccountRow(context, l),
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

  ChipItem _rateTypeChip(
    AppLocalizations l,
    String label,
    LoanRateType value,
  ) {
    return ChipItem(
      label: label,
      semanticLabel: l.loanRateTypeSemantic(label),
      variant: ChipVariant.choice,
      selected: _controller.rateType == value,
      onPressed: () => _controller.setRateType(value),
    );
  }

  Widget _endDateRow(BuildContext context, AppLocalizations l) {
    return SelectRow(
      name: l.loanEndDateLabel,
      semanticLabel: l.loanEndDateSpoken,
      value: _controller.endDate == null
          ? l.cardDateNotSet
          : formatDate(_controller.endDate!, DateStyle.monthYear),
      stackValue: true,
      onTap: () async {
        final selected = await showAccountDateSheet(
          context,
          initial: _controller.endDate ?? _localToday(),
          title: l.loanEndDateLabel,
          semanticLabel: l.loanEndDateSpoken,
        );
        if (selected != null) {
          _controller.setEndDate(selected);
        }
      },
    );
  }

  Widget _payingAccountRow(BuildContext context, AppLocalizations l) {
    return SelectRow(
      name: l.cardPayingAccountLabel,
      semanticLabel: l.cardPayingAccountSpoken,
      value: _payingName ?? l.cardPayingAccountNone,
      stackValue: true,
      onTap: () async {
        final accounts = await widget.accounts.listAccounts();
        if (!context.mounted) {
          return;
        }
        final account = await showAccountPicker(context, accounts: accounts);
        if (account != null) {
          setState(() => _payingName = account.name);
          _controller.setPayingAccount(account.id);
        }
      },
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

/// The local calendar date from the wall clock (AGENTS 6.3: only the widget
/// boundary reads it).
LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
