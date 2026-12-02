// X10 (DECISIONS HOME-EMPTY): Home always shows the summary. An empty vault
// shows "-" tile values and offers the Add chooser once.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/home_host.dart';
import 'package:contour/features/home/home_models.dart';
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

final class _MutableHomeGateway implements HomeGateway {
  _MutableHomeGateway(this.accounts);

  int accounts;
  int loads = 0;

  @override
  Future<HomeSummary> load() async {
    loads += 1;
    return HomeSummary(
      currencyCode: 'USD',
      month: LocalDate(2026, 10, 1),
      monthDay: 13,
      monthDays: 31,
      inboxCount: 0,
      repeatingCount: 0,
      accountCount: accounts,
      netWorthMinor: accounts == 0 ? null : 100000,
      netWorthSeries: const <HomeSeriesPoint>[],
      upcoming: const <HomeUpcomingItem>[],
    );
  }
}

void main() {
  testWidgets('an empty Home shows X10, dashes and one prompt', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gateway = _MutableHomeGateway(0);
    var prompts = 0;
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: gateway,
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onFirstEmpty: () async {
            prompts += 1;
            gateway.accounts = 1;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Get started'), findsNothing);
    expect(find.text('NET WORTH'), findsOneWidget);
    expect(prompts, 1, reason: 'one chooser prompt');
    expect(gateway.loads, 2, reason: 'the prompt reloads the summary');
  });

  testWidgets('a second load does not prompt again', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var prompts = 0;
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: _MutableHomeGateway(0),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onFirstEmpty: () async => prompts += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(prompts, 1);
  });

  testWidgets('Home with accounts opens X10 at once', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var prompts = 0;
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: _MutableHomeGateway(2),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onFirstEmpty: () async => prompts += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NET WORTH'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);
    expect(prompts, 0);
  });

  testWidgets('Home shows the close row until the month is closed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: FakeHomeGateway(summary: demoSummary),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onClose: () => opened += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.textContaining('Close September 2026'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('5 steps, about 8 minutes'), findsOneWidget);

    await tester.tap(find.textContaining('Close September 2026'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });
}
