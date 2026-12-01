// X13 (SPEC 4.4, 5.5; SCREENS X13): the main number on Home.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/home_main_number.dart';
import 'package:contour/features/home/x13_main_number.dart';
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
  testWidgets('the sheet shows the four numbers and returns the choice',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    HomeMainNumber? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              picked = await showMainNumberSheet(
                context,
                selected: HomeMainNumber.netWorth,
                summary: demoSummary,
                today: LocalDate(2026, 10, 13),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Main number on Home'), findsOneWidget);
    expect(find.text('Available until 12 Nov'), findsWidgets);
    expect(find.text('Net worth'), findsOneWidget);
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('Cash you can use now'), findsOneWidget);
    expect(find.text(r'$187,822'), findsOneWidget);
    expect(find.text(r'$3,940'), findsOneWidget);
    expect(find.text(r'$21,450'), findsOneWidget);

    await tester.tap(find.text('Spent this month'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use Spent this month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use Spent this month'));
    await tester.pumpAndSettle();

    expect(picked, HomeMainNumber.spentThisMonth);
  });

  testWidgets('Cancel returns no choice', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    HomeMainNumber? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              picked = await showMainNumberSheet(
                context,
                selected: HomeMainNumber.netWorth,
                summary: demoSummary,
                today: LocalDate(2026, 10, 13),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(picked, isNull);
  });

  testWidgets('a Missing summary shows Missing, never zero', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              await showMainNumberSheet(
                context,
                selected: HomeMainNumber.netWorth,
                summary: null,
                today: LocalDate(2026, 10, 13),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Missing'), findsWidgets);
    expect(find.text(r'$0'), findsNothing);
  });
}
