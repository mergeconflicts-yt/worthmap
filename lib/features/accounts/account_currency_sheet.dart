// X42b (SPEC 6.6): the currency sheet shared by the account forms.
//
// The list is the v1 set the Add forms offer. The sheet writes nothing; it
// returns the chosen code to the caller.
library;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// The currencies the v1 account forms offer (SPEC 7: English only).
const List<String> accountFormCurrencies = <String>[
  'USD',
  'EUR',
  'GBP',
  'JPY',
  'INR',
  'TWD',
];

/// Opens the currency sheet and returns the chosen code, or null on cancel.
Future<String?> showAccountCurrencySheet(
  BuildContext context, {
  required String current,
}) async {
  final l = AppLocalizations.of(context);
  return showAppSheet<String>(
    context,
    title: l.accountCurrencyTitle,
    semanticLabel: l.accountCurrencySpoken,
    children: <Widget>[
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        children: <Widget>[
          for (final code in accountFormCurrencies)
            PillPicker(
              label: code,
              semanticLabel: l.accountCurrencySemantic(code),
              selected: code == current,
              onPressed: () => Navigator.of(context).pop(code),
            ),
        ],
      ),
    ],
  );
}
