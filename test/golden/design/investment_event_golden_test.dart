@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/investments/event_draft.dart';
import 'package:contour/features/investments/c04_event_editor.dart';
import 'package:contour/features/investments/c04_event_models.dart';
import 'package:contour/features/investments/c04_new_security_sheet.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final class _Gateway implements InvestmentEventGateway {
  @override
  Future<EventOptions> loadOptions() async => EventOptions(
        accounts: const <EventAccount>[
          EventAccount(id: 'a1', name: 'Brokerage', currencyCode: 'USD'),
        ],
        securities: const <EventSecurity>[
          EventSecurity(
            id: 's1',
            symbol: 'NVDA',
            name: 'NVIDIA',
            exchange: 'Nasdaq',
            currencyCode: 'USD',
          ),
        ],
        today: LocalDate(2026, 12, 2),
      );

  @override
  Future<Decimal> heldQuantity({
    required String accountId,
    required String securityId,
    required LocalDate date,
  }) async =>
      Decimal.fromInt(158);

  @override
  Future<void> save(InvestmentEventDraft draft) async {}

  @override
  Future<EventSecurity> createSecurity(NewSecurityDraft draft) async =>
      EventSecurity(
        id: 's2',
        symbol: draft.symbol,
        name: draft.name,
        exchange: draft.exchange,
        currencyCode: draft.currencyCode,
      );
}

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('investment event ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1600 : 2300),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: C04EventEditor(
              gateway: _Gateway(),
              onClose: () {},
              onSaved: () {},
              today: LocalDate(2026, 12, 2),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_c04_event_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }

  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('new security ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1200 : 1900),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: Material(
              color: theme.$2.extension<ContourTokens>()!.surfacePage,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AppSheet(
                  title: 'New security',
                  semanticLabel: 'New security',
                  children: <Widget>[
                    C04NewSecuritySheet(
                      currencyCode: 'USD',
                      onSave: (_) {},
                      onCancel: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_c04_new_security_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
