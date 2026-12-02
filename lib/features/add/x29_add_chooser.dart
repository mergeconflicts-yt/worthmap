// X29 (SPEC 5.3; SCREENS X29): the Add chooser sheet.
//
// Every tab root opens this sheet, with the five entries in SPEC order
// (DECISIONS ADD-CHOOSER-ALL). The sheet inherits the opener's section
// (DESIGN 3). It writes nothing.
library;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// The X29 entries (SPEC 5.3). [AddChoice.repeating] appears only where the
/// screen names it first: the Plan tab (SPEC 5.3) and the repeating screens
/// (SPEC 5.5).
enum AddChoice { account, expense, income, transfer, importFile, repeating }

/// Opens the Add chooser over the current screen.
///
/// [first] puts one entry before the five. The Plan tab passes
/// [AddChoice.repeating], so "A repeating payment" is the first choice
/// (SPEC 5.3); the caption follows the first entry.
///
/// X29-COMPACT: the rows form one block with a 4 pt gap, so the list stays
/// short. AppSheet adds no gap between children, so the rows and the caption
/// arrive as one child.
Future<AddChoice?> showAddChooser(
  BuildContext context, {
  required String sectionLabel,
  AddChoice? first,
}) {
  final l = AppLocalizations.of(context);
  final repeating = first == AddChoice.repeating;
  final rows = <Widget>[
    if (repeating)
      _AddRow(
        choice: AddChoice.repeating,
        name: l.x29Repeating,
        line: l.x29RepeatingLine,
        icon: AppIcons.repeat,
      ),
    _AddRow(
      choice: AddChoice.account,
      name: l.x29Account,
      line: l.x29AccountLine,
      icon: AppIcons.bank,
    ),
    _AddRow(
      choice: AddChoice.expense,
      name: l.x29Expense,
      line: l.x29ExpenseLine,
      icon: AppIcons.receipt,
    ),
    _AddRow(
      choice: AddChoice.income,
      name: l.x29Income,
      line: l.x29IncomeLine,
      icon: AppIcons.chart,
    ),
    _AddRow(
      choice: AddChoice.transfer,
      name: l.x29Transfer,
      line: l.x29TransferLine,
      icon: AppIcons.repeat,
    ),
    _AddRow(
      choice: AddChoice.importFile,
      name: l.x29Import,
      line: l.x29ImportLine,
      icon: AppIcons.import,
    ),
  ];
  return showAppSheet<AddChoice>(
    context,
    title: l.x29Title,
    semanticLabel: l.x29Spoken(sectionLabel),
    children: <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var index = 0; index < rows.length; index++) ...<Widget>[
            if (index > 0) const VSpace(Space.xs),
            rows[index],
          ],
          const VSpace(Space.m),
          Text(
            repeating ? l.x29CaptionRepeating : l.x29Caption,
            style:
                AppText.caption.copyWith(color: context.tokens.textSecondary),
          ),
        ],
      ),
    ],
  );
}

class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.choice,
    required this.name,
    required this.line,
    required this.icon,
  });

  final AddChoice choice;
  final String name;
  final String line;
  final AppIconData icon;

  @override
  Widget build(BuildContext context) {
    return SelectRow(
      name: name,
      line: line,
      leading: IconTile(icon: icon),
      dense: true,
      semanticLabel: '$name. $line',
      onTap: () => Navigator.of(context).pop(choice),
    );
  }
}
