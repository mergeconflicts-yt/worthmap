// X43e (SPEC 4.5, 6.7; SCREENS X43e): gains and tax.
//
// The hero, the per-holding bars, the sales and the cost facts. A Missing
// figure shows Missing, never 0.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/investments/x43e_gains.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'gains_golden_view.dart';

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

  testWidgets('the hero and the facts show the year figures', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsGoldenView(),
        ),
      ),
    );

    expect(find.text('Gains and tax'), findsOneWidget);
    expect(find.text('Investments · USD'), findsOneWidget);
    expect(find.textContaining('31,600'), findsWidgets);
    expect(find.text(r'+32.2% on $98,200 invested.'), findsOneWidget);
    expect(find.text('REALISED'), findsOneWidget);
    expect(find.text(r'+$2,140'), findsWidgets);
    expect(find.text('in 2026'), findsWidgets);
    expect(find.byType(GainBars), findsOneWidget);
  });

  testWidgets('the All time chip shows the all-time figures', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsGoldenView(),
        ),
      ),
    );

    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();

    expect(find.text(r'+$6,880'), findsWidgets);
    expect(find.text(r'+$1,950'), findsWidgets);
    expect(find.text('all time'), findsWidgets);
  });

  testWidgets('the sales card names each sale', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Sales in 2026'));
    expect(find.text('AAPL'), findsWidgets);
    expect(find.text(r'+$1,610'), findsOneWidget);
  });

  testWidgets('the cost facts name average cost and the lots', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('Cost method'));
    expect(find.text('Average cost'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
  });

  testWidgets('the glossary opens from its row', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsGoldenView(),
        ),
      ),
    );

    await scrollTo(tester, find.text('What these numbers mean'));
    await tester.tap(find.text('What these numbers mean'));
    await tester.pumpAndSettle();

    expect(find.text('Invested'), findsOneWidget);
    expect(find.text('Realised gain'), findsOneWidget);
    expect(find.textContaining('never shown as 0%'), findsOneWidget);
  });

  testWidgets('a Missing read says Missing', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
          view: gainsMissingView(),
        ),
      ),
    );

    expect(find.text('Missing'), findsWidgets);
    expect(
      find.text('A holding has no value, so this gain is Missing.'),
      findsOneWidget,
    );
  });

  testWidgets('an unavailable read says so', (tester) async {
    await pumpScreen(
      tester,
      _app(
        X43eGains(
          gateway: const UnavailableGainsGateway(),
          onBack: () {},
        ),
      ),
    );

    expect(find.text('Gains are not available'), findsOneWidget);
  });
}
