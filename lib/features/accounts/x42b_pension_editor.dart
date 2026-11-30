// X42b (SPEC 6.6, 9.2; SCREENS X41c): the pension form.
//
// The statement value first, then the optional contribution parts and the
// rate that estimate later values. The screen is presentation only: it reads
// one controller, calls its setters, and returns the saved account to the
// caller. It writes nothing before Save (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_date_sheet.dart';
import 'account_models.dart';
import 'pension_setup_controller.dart';

class X42bPensionEditor extends StatefulWidget {
  const X42bPensionEditor({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.today,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final PensionGateway gateway;

  /// Close (X): writes nothing.
  final VoidCallback onClose;

  /// Save success: returns the new account to the caller, selected.
  final ValueChanged<AccountSummary> onSaved;

  /// The account currency default (the main currency).
  final String currencyCode;

  /// The local date for the default statement date.
  final LocalDate? today;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final PensionSetupController? controller;

  @override
  State<X42bPensionEditor> createState() => _X42bPensionEditorState();
}

class _X42bPensionEditorState extends State<X42bPensionEditor> {
  late final LocalDate _today = widget.today ?? _localToday();
  late final PensionSetupController _controller = widget.controller ??
      PensionSetupController(
        gateway: widget.gateway,
        today: _today,
        currencyCode: widget.currencyCode,
      );
  late final TextEditingController _nameField =
      TextEditingController(text: _controller.name);
  late final TextEditingController _contributionField =
      TextEditingController(text: _controller.contributionText);
  late final TextEditingController _employerField =
      TextEditingController(text: _controller.employerText);
  late final TextEditingController _rateField =
      TextEditingController(text: _controller.rateText);

  @override
  void dispose() {
    _nameField.dispose();
    _contributionField.dispose();
    _employerField.dispose();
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
        return FormScreen(
          close: AppIconButton(
            icon: AppIcons.close,
            variant: AppIconButtonVariant.onPage,
            semanticLabel: l.accountClose,
            onPressed: widget.onClose,
          ),
          primaryAction: AppButton(
            label: l.pensionSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.pensionKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.pensionKicker,
            ),
            Text(l.pensionTitle, style: AppText.titleScreen),
            _valueBlock(context, l),
            _detailsBlock(context, l),
            if (_controller.contributionWithoutRate)
              Text(
                l.pensionNoRate,
                style: AppText.caption.copyWith(color: tokens.textSecondary),
              ),
            if (_controller.status == PensionSetupStatus.failed)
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

  Widget _valueBlock(BuildContext context, AppLocalizations l) {
    final value = _controller.value;
    return GlassCard(
      title: l.pensionValueLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AmountInput(
            value: value == null ? null : ValueSpec.real(value),
            emptyText: l.accountBalanceMissing,
            emptySemanticLabel: l.pensionValueMissingSpoken,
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

  Widget _detailsBlock(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    return GlassCard(
      title: l.pensionDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.pensionNameSemantic,
            hint: l.pensionNameHint,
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
            label: l.pensionContributionLabel,
            semanticLabel: l.pensionContributionSemantic,
            hint: l.pensionContributionHint,
            helper: _controller.contributionInvalid
                ? l.pensionAmountInvalid
                : l.pensionAmountHelper(_controller.currencyCode),
            controller: _contributionField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setContribution,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.pensionEmployerLabel,
            semanticLabel: l.pensionEmployerSemantic,
            hint: l.pensionEmployerHint,
            helper: _controller.employerInvalid
                ? l.pensionAmountInvalid
                : l.pensionAmountHelper(_controller.currencyCode),
            controller: _employerField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _controller.setEmployerContribution,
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
          _statementRow(context, l),
          ToggleRow(
            name: l.accountNetWorthToggle,
            description: _controller.includeInNetWorth
                ? l.accountNetWorthOn
                : l.accountNetWorthOff,
            value: _controller.includeInNetWorth,
            semanticLabel: l.accountNetWorthToggle,
            onChanged: _controller.setIncludeInNetWorth,
          ),
          const VSpace(Space.xs),
          Text(
            l.pensionHelper,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _statementRow(BuildContext context, AppLocalizations l) {
    return SelectRow(
      name: l.pensionStatementLabel,
      line: l.pensionStatementHelper,
      semanticLabel: l.pensionStatementSpoken,
      value: formatDate(_controller.statementDate, DateStyle.monthYear),
      stackValue: true,
      onTap: () async {
        final selected = await showAccountDateSheet(
          context,
          initial: _controller.statementDate,
          title: l.pensionStatementTitle,
          semanticLabel: l.pensionStatementSpoken,
        );
        if (selected != null) {
          _controller.setStatementDate(selected);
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

/// The local calendar date from the wall clock. The controller receives it,
/// so the domain and the tests never read a clock directly (AGENTS 6.3).
LocalDate _localToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}
