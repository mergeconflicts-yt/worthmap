// X29 (SPEC 5.3; SCREENS X29): the Add chooser sheet.
//
// Home and Spending open the expense form directly. The other tab roots open
// this sheet, with the five entries in SPEC order. The sheet inherits the
// opener's section (DESIGN 3). It writes nothing.
library;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// The five X29 entries, in SPEC order.
enum AddChoice { account, expense, income, transfer, importFile }

/// Opens the Add chooser over the current screen.
Future<AddChoice?> showAddChooser(
  BuildContext context, {
  required String sectionLabel,
}) {
  final l = AppLocalizations.of(context);
  return showAppSheet<AddChoice>(
    context,
    title: l.x29Title,
    semanticLabel: l.x29Spoken(sectionLabel),
    children: <Widget>[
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
      const VSpace(Space.m),
      Text(
        l.x29Caption,
        style: AppText.caption.copyWith(color: context.tokens.textSecondary),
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
      semanticLabel: '$name. $line',
      onTap: () => Navigator.of(context).pop(choice),
    );
  }
}
