// X41b (SPEC 6.6; SCREENS X41bUpdateValue): the update-value sheet.
//
// Amount first, then the value date. Save returns the new value and date to
// the caller; Cancel writes nothing and keeps the old value (F10-E).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_date_sheet.dart';

/// The one result of the X41b sheet.
final class UpdatedAccountValue {
  const UpdatedAccountValue({required this.value, required this.date});

  final Money value;
  final LocalDate date;
}

/// The sheet content. It is public so a golden can render it directly.
class X41bUpdateValueSheet extends StatefulWidget {
  const X41bUpdateValueSheet({
    required this.initialValue,
    required this.initialDate,
    required this.currencyCode,
    required this.onSave,
    super.key,
  });

  /// The value now, or null when Missing.
  final Money? initialValue;
  final LocalDate initialDate;
  final String currencyCode;
  final ValueChanged<UpdatedAccountValue> onSave;

  @override
  State<X41bUpdateValueSheet> createState() => _X41bUpdateValueSheetState();
}

class _X41bUpdateValueSheetState extends State<X41bUpdateValueSheet> {
  late LocalDate _date = widget.initialDate;
  late String _amountText = _initialText();

  String _initialText() {
    final value = widget.initialValue;
    if (value == null) {
      return '';
    }
    final text = value.toDecimal().toString();
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  Currency get _currency => Currency.of(widget.currencyCode);

  Money? get _amount => _parse(_amountText);

  bool get _invalid =>
      _amountText.isNotEmpty && _amountText != '.' && _amount == null;

  Money? _parse(String text) {
    if (text.isEmpty || text == '.') {
      return null;
    }
    try {
      return Money.fromDecimal(Decimal.parse(text), _currency);
    } on Object {
      return null;
    }
  }

  void _pressKey(String key) {
    setState(() {
      if (key == '.') {
        if (_amountText.contains('.') || _currency.minorUnits == 0) {
          return;
        }
        _amountText = _amountText.isEmpty ? '0.' : '$_amountText.';
        return;
      }
      if (!RegExp(r'^\d$').hasMatch(key)) {
        return;
      }
      if (_amountText.contains('.') &&
          _amountText.length - _amountText.indexOf('.') - 1 >=
              _currency.minorUnits) {
        return;
      }
      _amountText = _amountText == '0' ? key : '$_amountText$key';
    });
  }

  void _deleteKey() {
    setState(() {
      if (_amountText.isNotEmpty) {
        _amountText = _amountText.substring(0, _amountText.length - 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final amount = _amount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AmountInput(
          value: amount == null ? null : ValueSpec.real(amount),
          emptyText: l.accountBalanceMissing,
          emptySemanticLabel: l.x41ValueMissingSpoken,
        ),
        if (_invalid) ...<Widget>[
          const VSpace(Space.xs),
          Text(
            l.x41ValueInvalid,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
        ],
        const VSpace(Space.s),
        Keypad(
          onDigit: _pressKey,
          onDelete: _deleteKey,
          deleteLabel: l.accountDelete,
          decimalLabel: l.accountDecimal,
        ),
        const VSpace(Space.l),
        SelectRow(
          name: l.x41ValueDateLabel,
          semanticLabel: l.x41ValueDateSpoken,
          value: formatDate(_date, DateStyle.monthYear),
          stackValue: true,
          onTap: () async {
            final selected = await showAccountDateSheet(
              context,
              initial: _date,
              title: l.x41ValueDateLabel,
              semanticLabel: l.x41ValueDateSpoken,
            );
            if (selected != null) {
              setState(() => _date = selected);
            }
          },
        ),
        const VSpace(Space.l),
        AppButton(
          label: l.x41ValueSave,
          onPressed: amount == null || _invalid
              ? null
              : () => widget.onSave(
                    UpdatedAccountValue(value: amount, date: _date),
                  ),
        ),
        const VSpace(Space.s),
        AppButton(
          label: l.x41ValueCancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Opens X41b and returns the new value, or null on Cancel.
Future<UpdatedAccountValue?> showX41bUpdateValue(
  BuildContext context, {
  required Money? value,
  required LocalDate date,
  required String currencyCode,
}) {
  final l = AppLocalizations.of(context);
  return showAppSheet<UpdatedAccountValue>(
    context,
    title: l.x41ValueTitle,
    semanticLabel: l.x41ValueTitle,
    children: <Widget>[
      X41bUpdateValueSheet(
        initialValue: value,
        initialDate: date,
        currencyCode: currencyCode,
        onSave: (result) => Navigator.of(context).pop(result),
      ),
    ],
  );
}
