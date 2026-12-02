// X43h (SPEC 4.5, 6.7; SCREENS X43h): investment insights.
//
// Today, the currency split and effect, and the costs. Facts only; a Missing
// figure is never zero.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/allocation.dart';
import 'package:contour/features/investments/insights_models.dart';
import 'package:contour/features/investments/x43h_insights.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'insights_golden_view.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

void main() {
  Future<void> pumpScreen(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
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

  testWidgets('the today card names the movers and the largest',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43hInsights(
          gateway: const UnavailableInsightsGateway(),
          onBack: () {},
          view: insightsGoldenView(),
        ),
      ),
    );

    expect(find.text('Investment insights'), findsOneWidget);
    expect(find.text('Calculated on this phone'), findsOneWidget);
    expect(find.text('NVDA'), findsWidgets);
    expect(find.text('+1.1%'), findsOneWidget);
    expect(find.text('-0.4%'), findsOneWidget);
    expect(find.textContaining('of investments'), findsOneWidget);
  });

  testWidgets('the currency card shows the split and the effect',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43hInsights(
          gateway: const UnavailableInsightsGateway(),
          onBack: () {},
          view: insightsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Currency effect'));
    expect(find.byType(SplitBar), findsOneWidget);
    expect(find.text('USD'), findsWidgets);
    expect(find.textContaining('694'), findsOneWidget);
    expect(find.textContaining('INR, TWD'), findsOneWidget);
  });

  testWidgets('the costs card names money added, lots and actions',
      (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43hInsights(
          gateway: const UnavailableInsightsGateway(),
          onBack: () {},
          view: insightsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Money added each month'));
    expect(find.text(r'$500'), findsOneWidget);
    expect(find.text('Average cost'), findsOneWidget);
    expect(find.text('1 split'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
  });

  testWidgets('a Missing view says Missing and no movers', (tester) async {
    final view = insightsGoldenView();
    final empty = InsightsView(
      currency: view.currency,
      year: view.year,
      movers: <InsightMover>[],
      largestSymbol: null,
      largestShare: null,
      currencies: <AllocationGroup>[],
      currencyEffect: null,
      effectCurrencies: <String>[],
      monthlyAdded: null,
      monthlyNames: <String>[],
      lots: 0,
      lotsOverOneYear: 0,
      feesThisYear: null,
      splitsThisYear: 0,
    );
    await pumpScreen(
      tester,
      _app(
        X43hInsights(
          gateway: const UnavailableInsightsGateway(),
          onBack: () {},
          view: empty,
        ),
      ),
    );

    expect(find.text('No change recorded'), findsOneWidget);
    expect(find.text('Missing'), findsWidgets);
  });

  testWidgets('an unavailable read says so', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43hInsights(
          gateway: const UnavailableInsightsGateway(),
          onBack: () {},
        ),
      ),
    );

    expect(find.text('Insights are not available'), findsOneWidget);
  });
}
