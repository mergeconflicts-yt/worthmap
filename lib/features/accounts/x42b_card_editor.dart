// X42b (SPEC 6.6, 9.2; SCREENS X48): the credit card form.
//
// The owed balance first, then the limit and the statement facts. The minimum
// comes from each statement, so the form states that instead of inventing a
// rule (DECISIONS P4-CARD-MINIMUM-RULE). The screen writes nothing before Save
// (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_date_sheet.dart';
import 'account_models.dart';
import 'account_picker_sheet.dart';
import 'card_setup_controller.dart';

class X42bCardEditor extends StatefulWidget {
  const X42bCardEditor({
    required this.gateway,
    required this.accounts,
    required this.onClose,
    required this.onSaved,
    this.today,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final CardGateway gateway;

  /// The read port for the paying-account picker.
  final AccountsGateway accounts;

  final VoidCallback onClose;
  final ValueChanged<AccountSummary> onSaved;
  final LocalDate? today;

  /// The account currency default (the main currency).
  final String currencyCode;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final CardSetupController? controller;

  @override
  State<X42bCardEditor> createState() => _X42bCardEditorState();
}

class _X42bCardEditorState extends State<X42bCardEditor> {
  late final CardSetupController _controller = widget.controller ??
      CardSetupController(
        gateway: widget.gateway,
        currencyCode: widget.currencyCode,
      );
  late final TextEditingController _nameField =
      TextEditingController(text: _controller.name);
  late final TextEditingController _limitField =
      TextEditingController(text: _controller.limitText);
  late final TextEditingController _statementDayField =
      TextEditingController(text: _controller.statementDayText);
  late final TextEditingController _dueDayField =
      TextEditingController(text: _controller.dueDayText);
  late final TextEditingController _feeField =
      TextEditingController(text: _controller.annualFeeText);
  String? _payingName;

  @override
  void dispose() {
    _nameField.dispose();
    _limitField.dispose();
    _statementDayField.dispose();
    _dueDayField.dispose();
    _feeField.dispose();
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
        final balance = _controller.balance;
        return FormScreen(
          close: AppIconButton(
            icon: AppIcons.close,
            variant: AppIconButtonVariant.onPage,
            semanticLabel: l.accountClose,
            onPressed: widget.onClose,
          ),
          primaryAction: AppButton(
            label: l.cardSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.cardKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.cardKicker,
            ),
            Text(l.cardTitle, style: AppText.titleScreen),
            GlassCard(
              title: l.cardBalanceLabel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AmountInput(
                    value: balance == null ? null : ValueSpec.real(balance),
                    emptyText: l.accountBalanceMissing,
                    emptySemanticLabel: l.cardBalanceMissingSpoken,
                  ),
                  if (balance != null) ...<Widget>[
                    const VSpace(Space.xs),
                    MoneyText(
                      ValueSpec.real(balance),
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
            if (_controller.status == CardSetupStatus.failed)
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
      title: l.cardDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.cardNameSemantic,
            hint: l.cardNameHint,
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
            label: l.cardLimitLabel,
            semanticLabel: l.cardLimitSemantic,
            hint: l.cardLimitHint,
            helper: _controller.limitInvalid
                ? l.cardAmountInvalid
                : l.cardAmountHelper(_controller.currencyCode),
            controller: _limitField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setLimit,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.cardStatementDayLabel,
            semanticLabel: l.cardStatementDaySemantic,
            hint: l.cardDayHint,
            helper: _controller.statementDayInvalid ? l.cardDayInvalid : null,
            controller: _statementDayField,
            keyboardType: TextInputType.number,
            onChanged: _controller.setStatementDay,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.cardDueDayLabel,
            semanticLabel: l.cardDueDaySemantic,
            hint: l.cardDayHint,
            helper: _controller.dueDayInvalid ? l.cardDayInvalid : null,
            controller: _dueDayField,
            keyboardType: TextInputType.number,
            onChanged: _controller.setDueDay,
          ),
          const VSpace(Space.xs),
          Text(
            l.cardMinimumFromStatement,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
          _payingAccountRow(context, l),
          AppField(
            label: l.cardAnnualFeeLabel,
            semanticLabel: l.cardAnnualFeeSemantic,
            hint: l.cardAnnualFeeHint,
            helper: _controller.feeInvalid
                ? l.cardAmountInvalid
                : l.cardAmountHelper(_controller.currencyCode),
            controller: _feeField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setAnnualFee,
          ),
          if (_controller.annualFee != null)
            SelectRow(
              name: l.cardAnnualFeeDateLabel,
              semanticLabel: l.cardAnnualFeeDateSpoken,
              value: _controller.annualFeeDate == null
                  ? l.cardDateNotSet
                  : formatDate(
                      _controller.annualFeeDate!,
                      DateStyle.monthYear,
                    ),
              stackValue: true,
              onTap: () async {
                final selected = await showAccountDateSheet(
                  context,
                  initial: _controller.annualFeeDate ?? _localToday(),
                  title: l.cardAnnualFeeDateLabel,
                  semanticLabel: l.cardAnnualFeeDateSpoken,
                );
                if (selected != null) {
                  _controller.setAnnualFeeDate(selected);
                }
              },
            ),
          if (_controller.feePairInvalid)
            Text(
              l.cardFeePairInvalid,
              style: AppText.caption.copyWith(color: tokens.textSecondary),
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
