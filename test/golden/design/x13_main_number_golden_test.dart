@Tags(<String>['golden'])
library;

import 'dart:async';

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/home/home_main_number.dart';
import 'package:contour/features/home/x13_main_number.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/home/fake_home_gateway.dart';
import 'golden_harness.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('main number ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1400 : 2200),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => unawaited(
                    showMainNumberSheet(
                      context,
                      selected: HomeMainNumber.netWorth,
                      summary: demoSummary,
                      today: LocalDate(2026, 10, 13),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x13_main_number_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
