@Tags(<String>['golden'])
library;

import 'dart:async';

import 'package:contour/design/design.dart';
import 'package:contour/features/add/x29_add_chooser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('add chooser ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 900 : 1500),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => unawaited(
                    showAddChooser(context, sectionLabel: 'Wealth'),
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
            'screens_x29_add_chooser_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
