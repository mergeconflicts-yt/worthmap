// X29 (SPEC 5.3; SCREENS X29): the Add chooser sheet.
import 'package:contour/design/design.dart';
import 'package:contour/features/add/x29_add_chooser.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

void main() {
  testWidgets('the sheet lists the five entries and returns the choice', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AddChoice? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              picked = await showAddChooser(context, sectionLabel: 'Wealth');
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Something you own or owe'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.text('Import a file'), findsOneWidget);

    // X29-COMPACT: dense rows with a 4 pt gap, not 78 pt rows with a 12 pt
    // gap. Each row keeps a touch target of at least 44 pt.
    final rows = find.byType(SelectRow);
    expect(rows, findsNWidgets(5));
    for (var index = 0; index < 5; index += 1) {
      final row = rows.at(index);
      expect(
        tester.getSize(row).height,
        greaterThanOrEqualTo(SizeTokens.touchMin),
      );
      if (index > 0) {
        final previous = rows.at(index - 1);
        final gap = tester.getTopLeft(row).dy -
            tester.getTopLeft(previous).dy -
            tester.getSize(previous).height;
        expect(gap, Space.xs);
      }
    }

    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();

    expect(picked, AddChoice.income);
    expect(find.text('Something you own or owe'), findsNothing);
  });

  testWidgets('the Plan tab chooser puts the repeating payment first', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AddChoice? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              picked = await showAddChooser(
                context,
                sectionLabel: 'Plan',
                first: AddChoice.repeating,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final rows = find.byType(SelectRow);
    expect(rows, findsNWidgets(6));
    expect(
      find.descendant(of: rows.first, matching: find.text('Repeating payment')),
      findsOneWidget,
    );
    expect(
      find.text('The first choice is a repeating payment.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Repeating payment'));
    await tester.pumpAndSettle();

    expect(picked, AddChoice.repeating);
  });
}
