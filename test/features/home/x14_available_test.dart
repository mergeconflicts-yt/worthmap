// X14 (SPEC 4.4; SCREENS X14): the available breakdown.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/x14_available.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_home_gateway.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.home, child: child),
    );

void main() {
  testWidgets('the sheet shows cash, due and their difference', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var closed = 0;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              await showAvailableSheet(
                context,
                summary: demoSummary,
                today: LocalDate(2026, 10, 13),
              );
              closed += 1;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // cash 21,450 less due 2,432.99.
    expect(find.text(r'How $19,017.01 adds up'), findsOneWidget);
    expect(
      find.text(
        r'Cash you can use, $21,450, less $2,432.99 due before 12 Nov.',
      ),
      findsOneWidget,
    );
    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('First Bank'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Harbor Bank'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text(r'−$17.99'), findsWidgets);
    expect(find.text('Available'), findsWidgets);
    expect(find.text('Done'), findsOneWidget);

    await tester.ensureVisible(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(closed, 1);
  });
}
