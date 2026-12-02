// X15 (SPEC 6.2, 6.5; SCREENS X15): local search.
import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/search/search_models.dart';
import 'package:contour/features/search/x15_search.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class _FakeSearch implements SearchGateway {
  _FakeSearch(this.results);

  SearchResults results;
  String? last;

  @override
  Future<SearchResults> search(String query) async {
    last = query;
    return results;
  }
}

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.home, child: child),
    );

final SearchResults _results = SearchResults(
  query: 'coffee',
  payments: <SearchPayment>[
    SearchPayment(
      id: 'p1',
      name: 'Starbucks',
      date: LocalDate(2026, 10, 13),
      accountName: 'Visa card',
      amountMinor: -640,
      currencyCode: 'USD',
    ),
  ],
  merchants: <SearchMerchant>[
    const SearchMerchant(
      name: 'Starbucks',
      count: 3,
      categoryId: 'c-dining',
      categoryName: 'Dining',
    ),
  ],
  accounts: <SearchAccountRow>[
    const SearchAccountRow(id: 'a1', name: 'Coffee fund'),
  ],
);

void main() {
  testWidgets('the results show payments, merchants and accounts',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gateway = _FakeSearch(_results);
    await tester.pumpWidget(
      _app(X15Search(gateway: gateway, onBack: () {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('Search'), findsWidgets);
    expect(find.text('Payments'), findsWidgets);
    expect(find.text('Merchant'), findsOneWidget);
    expect(find.text('Starbucks'), findsWidgets);
    expect(find.text('Visa card'), findsNothing);
    expect(find.textContaining('13 Oct · Visa card'), findsOneWidget);
    expect(find.text('Coffee fund'), findsOneWidget);
    expect(find.text('Search runs on this phone only.'), findsOneWidget);
  });

  testWidgets('a merchant opens its category and an account opens X41',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final merchants = <String>[];
    final accounts = <String>[];
    final payments = <String>[];
    await tester.pumpWidget(
      _app(
        X15Search(
          gateway: _FakeSearch(_results),
          onBack: () {},
          onOpenPayment: payments.add,
          onOpenMerchant: merchants.add,
          onOpenAccount: accounts.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Starbucks').first);
    await tester.pumpAndSettle();
    expect(merchants, <String>['c-dining']);

    await tester.tap(find.text('Coffee fund'));
    await tester.pumpAndSettle();
    expect(accounts, <String>['a1']);

    await tester.tap(find.textContaining('13 Oct · Visa card'));
    await tester.pumpAndSettle();
    expect(payments, <String>['p1']);
  });

  testWidgets('a typed query reaches the gateway', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gateway = _FakeSearch(_results);
    await tester.pumpWidget(
      _app(X15Search(gateway: gateway, onBack: () {})),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'coffee');
    await tester.pumpAndSettle();

    expect(gateway.last, 'coffee');
  });

  testWidgets('the Merchants chip hides the payments card', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(X15Search(gateway: _FakeSearch(_results), onBack: () {})),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Merchants'));
    await tester.pumpAndSettle();

    expect(find.text('Merchant'), findsOneWidget);
    expect(find.textContaining('13 Oct · Visa card'), findsNothing);
  });

  testWidgets('no result shows the empty words', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        X15Search(
          gateway: _FakeSearch(const SearchResults(query: 'zzz')),
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No result.'), findsOneWidget);
  });
}
