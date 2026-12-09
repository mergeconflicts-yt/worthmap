// X42b (SPEC 6.6, 9.2; SCREENS X42b): the gold and silver form.
//
// Weight, unit and purity first, then the optional price per unit and the
// value it gives. A missing price shows Missing, never zero. The screen is
// presentation only: it reads one controller, calls its setters, and returns
// the saved account to the caller. It writes nothing before Save (SPEC 8.16).
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_currency_sheet.dart';
import 'account_models.dart';
import 'precious_metal_setup_controller.dart';

class X42bPreciousMetalEditor extends StatefulWidget {
  const X42bPreciousMetalEditor({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    required this.today,
    this.controller,
    this.currencyCode = 'USD',
    super.key,
  });

  final PreciousMetalGateway gateway;
  final VoidCallback onClose;
  final ValueChanged<AccountSummary> onSaved;

  /// The local date for the value preview.
  final LocalDate today;

  /// Test and golden seam: a prepared draft. The caller owns it.
  final PreciousMetalSetupController? controller;

  /// The account currency default (the main currency).
  final String currencyCode;

  @override
  State<X42bPreciousMetalEditor> createState() =>
      _X42bPreciousMetalEditorState();
}

class _X42bPreciousMetalEditorState extends State<X42bPreciousMetalEditor> {
  late final PreciousMetalSetupController _controller = widget.controller ??
      PreciousMetalSetupController(
        gateway: widget.gateway,
        today: widget.today,
        currencyCode: widget.currencyCode,
      );
  late final TextEditingController _nameField =
      TextEditingController(text: _controller.name);
  late final TextEditingController _weightField =
      TextEditingController(text: _controller.weightText);
  late final TextEditingController _purityField =
      TextEditingController(text: _controller.purityText);
  late final TextEditingController _priceField =
      TextEditingController(text: _controller.priceText);

  @override
  void dispose() {
    _nameField.dispose();
    _weightField.dispose();
    _purityField.dispose();
    _priceField.dispose();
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
            label: l.metalSave,
            onPressed: _controller.canSave ? _save : null,
          ),
          children: <Widget>[
            Text(
              l.metalKicker.toUpperCase(),
              style: AppText.labelCaps.copyWith(color: role.text),
              semanticsLabel: l.metalKicker,
            ),
            Text(l.metalTitle, style: AppText.titleScreen),
            _weightBlock(context, l),
            _detailsBlock(context, l),
            _valueBlock(context, l),
            if (_controller.status == PreciousMetalSetupStatus.failed)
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

  Widget _weightBlock(BuildContext context, AppLocalizations l) {
    return GlassCard(
      title: l.metalWeightTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.metalWeightLabel,
            semanticLabel: l.metalWeightSemantic,
            hint: l.metalWeightHint,
            helper: _controller.weightInvalid ? l.metalWeightInvalid : null,
            controller: _weightField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            onChanged: _controller.setWeight,
          ),
          const VSpace(Space.l),
          PillPicker(
            label: _unitShort(l, _controller.unit),
            semanticLabel: l.metalUnitSemantic(
              _unitName(l, _controller.unit),
            ),
            onPressed: () => _chooseUnit(context),
          ),
        ],
      ),
    );
  }

  Widget _detailsBlock(BuildContext context, AppLocalizations l) {
    final unit = _unitPriceName(l, _controller.unit);
    return GlassCard(
      title: l.metalDetailsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppField(
            label: l.accountNameLabel,
            semanticLabel: l.metalNameSemantic,
            hint: l.metalNameHint,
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
            label: l.metalPurityLabel,
            semanticLabel: l.metalPuritySemantic,
            hint: l.metalPurityHint,
            helper: _controller.purityInvalid
                ? l.metalPurityInvalid
                : l.metalPurityHelper,
            controller: _purityField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            onChanged: _controller.setPurity,
          ),
          const VSpace(Space.l),
          AppField(
            label: l.metalPriceLabel(unit),
            semanticLabel: l.metalPriceSemantic(unit),
            hint: l.metalPriceHint,
            helper: _controller.priceInvalid
                ? l.metalPriceInvalid
                : l.metalPriceHelper,
            controller: _priceField,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onChanged: _controller.setPrice,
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

  Widget _valueBlock(BuildContext context, AppLocalizations l) {
    final tokens = context.tokens;
    final amount = _controller.valueToday;
    final presentation = formatValueState(
      amount == null
          ? ValueSpec.missing(l.wealthMissing)
          : ValueSpec.estimated(amount, l.wealthEstimated),
    );
    return GlassCard(
      title: l.metalValueTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectRow(
            name: l.metalValueRow,
            value: presentation.text,
            chevron: false,
            stackValue: true,
          ),
          const VSpace(Space.s),
          Text(
            l.metalValueCaption(_unitPriceName(l, _controller.unit)),
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseUnit(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final selected = await showAppSheet<WeightUnit>(
      context,
      title: l.metalUnitSheetTitle,
      semanticLabel: l.metalUnitSheetSpoken,
      children: <Widget>[
        for (final unit in WeightUnit.values)
          SelectRow(
            name: _unitName(l, unit),
            value: _unitShort(l, unit),
            semanticLabel: _unitName(l, unit),
            onTap: () => Navigator.of(context).pop(unit),
          ),
      ],
    );
    if (selected != null) {
      _controller.setUnit(selected);
    }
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

  static String _unitShort(AppLocalizations l, WeightUnit unit) =>
      switch (unit) {
        WeightUnit.gram => l.metalUnitGramShort,
        WeightUnit.ounce => l.metalUnitOunceShort,
      };

  static String _unitPriceName(AppLocalizations l, WeightUnit unit) =>
      switch (unit) {
        WeightUnit.gram => l.metalUnitGramSingular,
        WeightUnit.ounce => l.metalUnitOunceSingular,
      };

  static String _unitName(AppLocalizations l, WeightUnit unit) =>
      switch (unit) {
        WeightUnit.gram => l.metalUnitGram,
        WeightUnit.ounce => l.metalUnitOunce,
      };
}
