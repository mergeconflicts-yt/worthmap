// X42b (SPEC 6.6, 9.2; SCREENS X41e): the vehicle form.
//
// The value today first, then the name and the depreciation rate that make the
// estimate. The screen writes nothing before Save (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_models.dart';
import 'vehicle_setup_controller.dart';

class X42bVehicleEditor extends StatefulWidget {
  const X42bVehicleEditor({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final VehicleGateway gateway;
  final VoidCallback onClose;
  final ValueChanged<AccountSummary> onSaved;

  /// The account currency default (the main currency).
  final String currencyCode;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final VehicleSetupController? controller;

  @override
  State<X42bVehicleEditor> createState() => _X42bVehicleEditorState();
}

class _X42bVehicleEditorState extends State<X42bVehicleEditor> {
  late final VehicleSetupController _controller = widget.controller ??
      VehicleSetupController(
        gateway: widget.gateway,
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
        final value = _controller.value;
        return FormScreen(
          close: AppIconButton(
            icon: AppIcons.close,
            variant: AppIconButtonVariant.onPage,
            semanticLabel: l.accountClose,
            onPressed: widget.onClose,
          ),
          primaryAction: AppButton(
            label: l.vehicleSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.vehicleKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.vehicleKicker,
            ),
            Text(l.vehicleTitle, style: AppText.titleScreen),
            GlassCard(
              title: l.vehicleValueLabel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AmountInput(
                    value: value == null ? null : ValueSpec.real(value),
                    emptyText: l.accountBalanceMissing,
                    emptySemanticLabel: l.vehicleValueMissingSpoken,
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
            ),
            _detailsBlock(context, l),
            if (_controller.status == VehicleSetupStatus.failed)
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
    return GlassCard(
      title: l.vehicleDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.vehicleNameSemantic,
            hint: l.vehicleNameHint,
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
            label: l.vehicleDepreciationLabel,
            semanticLabel: l.vehicleDepreciationSemantic,
            hint: l.vehicleDepreciationHint,
            helper: _controller.rateInvalid
                ? l.vehicleDepreciationInvalid
                : l.vehicleDepreciationHelper,
            controller: _rateField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onChanged: _controller.setRate,
          ),
          const VSpace(Space.l),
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
