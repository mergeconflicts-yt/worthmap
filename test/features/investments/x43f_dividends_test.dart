// X43f (SPEC 4.5; SCREENS X43f): dividends.
//
// The hero, the calendar and the holdings with the yield on cost. An expected
// amount is an estimate; a Missing total is never zero.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/investments/x43f_dividends.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dividends_golden_view.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

void main() {
  Future<void> pumpScreen(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(child);
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 12; attempt++) {
      if (finder.evaluate().isNotEmpty) {
        return;
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the hero shows the year and the two windows', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43fDividends(
          gateway: const UnavailableDividendsGateway(),
          onBack: () {},
          view: dividendsGoldenView(),
        ),
      ),
    );

    expect(find.text('Dividends'), findsOneWidget);
    expect(find.textContaining('410'), findsWidgets);
    expect(find.textContaining('Received from 6 holdings'), findsOneWidget);
    expect(find.textContaining('Last 12 months'), findsOneWidget);
    expect(find.textContaining('Expected, Est.'), findsOneWidget);
    expect(find.byType(DividendCalendar), findsOneWidget);
  });

  testWidgets('the calendar shows received and expected months',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43fDividends(
          gateway: const UnavailableDividendsGateway(),
          onBack: () {},
          view: dividendsGoldenView(),
        ),
      ),
    );

    expect(find.text('Jan'), findsWidgets);
    expect(find.text('Dec'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
  });

  testWidgets('the holdings card shows the yield on cost', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43fDividends(
          gateway: const UnavailableDividendsGateway(),
          onBack: () {},
          view: dividendsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('By holding'));
    expect(find.text('VTI'), findsOneWidget);
    expect(find.textContaining('0.7%'), findsOneWidget);
  });

  testWidgets('a Missing total says Missing', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43fDividends(
          gateway: const UnavailableDividendsGateway(),
          onBack: () {},
          view: dividendsMissingView(),
        ),
      ),
    );

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text('A dividend has no rate, so this total is Missing.'),
      findsOneWidget,
    );
  });

  testWidgets('an unavailable read says so', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43fDividends(
          gateway: const UnavailableDividendsGateway(),
          onBack: () {},
        ),
      ),
    );

    expect(find.text('Dividends are not available'), findsOneWidget);
  });
}
