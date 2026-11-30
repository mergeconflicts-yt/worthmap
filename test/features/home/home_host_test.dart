// X03/X10 (SPEC 6.1): Home chooses the first-run screen from the account
// count, and the first saved account switches it to the summary.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/home_host.dart';
import 'package:contour/features/home/home_models.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.home, child: child),
    );

Finder _text(String value) => find.byWidgetPredicate(
      (Widget widget) =>
          widget is Text &&
          (widget.data ?? '').replaceAll('\u200B', '').trim() == value,
    );

final class _MutableHomeGateway implements HomeGateway {
  _MutableHomeGateway(this.accounts);

  int accounts;

  @override
  Future<HomeSummary> load() async => HomeSummary(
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

void main() {
  testWidgets('the first saved account switches X03 to X10', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gateway = _MutableHomeGateway(0);
    var opened = 0;
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: gateway,
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onAddAccount: () async {
            opened += 1;
            gateway.accounts = 1;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Get started'), findsOneWidget);
    expect(_text('Add a bank, card or investment'), findsOneWidget);

    await tester.ensureVisible(_text('Add a bank, card or investment'));
    await tester.pump();
    await tester.tap(_text('Add a bank, card or investment'));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.text('NET WORTH'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);
  });

  testWidgets('Home with accounts opens X10 at once', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        HomeHost(
          gateway: _MutableHomeGateway(2),
          onInbox: () {},
          onSettings: () {},
          onSpending: () {},
          onAddAccount: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NET WORTH'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);
  });
}
