// X40b (SPEC 4.6; SCREENS X40b): About net worth.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/numbers/net_worth_bridge.dart';
import 'package:contour/features/home/x40b_about.dart';
import 'package:contour/features/wealth/wealth_models.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.home, child: child),
    );

WealthView _view() => WealthView(
      currencyCode: 'USD',
      today: LocalDate(2026, 10, 13),
      period: WealthPeriod.oneMonth,
      netWorthMinor: 18782200,
      changeMinor: 549000,
      changeShare: Percent.fromPoints(Decimal.parse('3.0')),
      points: const <WealthPoint>[],
      ownMinor: 19746200,
      oweMinor: 964000,
      ownTypes: const <WealthType>[
        WealthType(kind: WealthTypeKind.cash, amountMinor: 2145000, count: 2),
        WealthType(
          kind: WealthTypeKind.investments,
          amountMinor: 12980000,
          count: 1,
        ),
      ],
      oweTypes: const <WealthType>[
        WealthType(kind: WealthTypeKind.card, amountMinor: 964000, count: 1),
      ],
      accountCount: 9,
      inboxCount: 0,
    );

void main() {
  testWidgets('the sheet explains the number and its parts', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var closed = 0;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              await showAboutNetWorthSheet(
                context,
                today: LocalDate(2026, 10, 13),
                currencyCode: 'USD',
                accountCount: 9,
                view: _view(),
                bridge: NetWorthBridgeAvailable(
                  NetWorthBridge(
                    opening: Money.fromMinor(18233200, Currency.usd),
                    closing: Money.fromMinor(18782200, Currency.usd),
                    kept: Money.fromMinor(426000, Currency.usd),
                    markets: Money.fromMinor(178000, Currency.usd),
                    currency: Money.fromMinor(-55000, Currency.usd),
                    values: Money.fromMinor(0, Currency.usd),
                  ),
                ),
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

    expect(find.text('About net worth'), findsOneWidget);
    expect(find.text('NET WORTH · 13 OCT'), findsOneWidget);
    expect(find.text(r'$187,822'), findsOneWidget);
    expect(
      find.text(
        r'Net worth: what you own, $197,462, less what you owe, $9,640.',
      ),
      findsOneWidget,
    );
    expect(find.text('9 accounts'), findsOneWidget);
    expect(find.text('Change this month'), findsOneWidget);
    expect(find.text(r'+$5,490 · +3.0%'), findsOneWidget);
    expect(find.text('You kept'), findsOneWidget);
    expect(find.text(r'+$4,260'), findsOneWidget);
    expect(find.text('Markets'), findsOneWidget);
    expect(find.text(r'+$1,780'), findsOneWidget);
    expect(find.text('Currency'), findsWidgets);
    expect(find.text(r'−$550'), findsOneWidget);
    expect(find.text('Values'), findsNothing, reason: 'a zero part is hidden');
    expect(find.text('Parts'), findsOneWidget);
    expect(find.text('Cash and bank'), findsOneWidget);
    expect(find.text('Investments'), findsWidgets);
    expect(find.text('Cards'), findsOneWidget);

    await tester.ensureVisible(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(closed, 1);
  });

  testWidgets('a missing view shows Missing, never zero', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async {
              await showAboutNetWorthSheet(
                context,
                today: LocalDate(2026, 10, 13),
                currencyCode: 'USD',
                accountCount: 0,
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
