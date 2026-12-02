@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/search/search_models.dart';
import 'package:contour/features/search/x15_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final class _FakeSearch implements SearchGateway {
  @override
  Future<SearchResults> search(String query) async => SearchResults(
        query: query,
        payments: <SearchPayment>[
          SearchPayment(
            id: 'p1',
            name: 'Starbucks',
            date: LocalDate(2026, 10, 13),
            accountName: 'Visa card',
            amountMinor: -640,
            currencyCode: 'USD',
          ),
          SearchPayment(
            id: 'p2',
            name: 'Starbucks',
            date: LocalDate(2026, 10, 9),
            accountName: 'Visa card',
            amountMinor: -590,
            currencyCode: 'USD',
          ),
        ],
        merchants: const <SearchMerchant>[
          SearchMerchant(
            name: 'Starbucks',
            count: 3,
            categoryId: 'c-dining',
            categoryName: 'Dining',
          ),
        ],
        accounts: const <SearchAccountRow>[
          SearchAccountRow(id: 'a1', name: 'Coffee fund'),
        ],
      );
}

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('search ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1200 : 2000),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: X15Search(
              gateway: _FakeSearch(),
              onBack: () {},
              initialQuery: 'starbucks',
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x15_search_${theme.$1}_${scale}x.png'),
        );
      });
    }
  }
}
