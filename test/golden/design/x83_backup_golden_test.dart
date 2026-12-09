@Tags(<String>['golden'])
library;

import 'package:contour/app/recovery_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/settings/x83_backup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final RecoveryView _view = RecoveryView(
  weekly: true,
  snapshots: <RecoverySnapshot>[
    RecoverySnapshot(
      label: 'snap-3',
      createdAt: DateTime(2026, 10, 11, 9, 2),
      bytes: 2400000,
    ),
    RecoverySnapshot(
      label: 'snap-2',
      createdAt: DateTime(2026, 10, 4, 9, 1),
      bytes: 2400000,
    ),
    RecoverySnapshot(
      label: 'snap-1',
      createdAt: DateTime(2026, 9, 27, 9, 3),
      bytes: 2300000,
    ),
    RecoverySnapshot(
      label: 'snap-0',
      createdAt: DateTime(2026, 9, 20, 9, 0),
      bytes: 2200000,
    ),
  ],
);

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('private recovery ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 2000 : 2900),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.home,
            textScale: scale,
            child: X83Backup(
              gateway: const UnavailableRecoveryGateway(),
              onBack: () {},
              view: _view,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screens_x83_recovery_${theme.$1}_${scale}x.png'),
        );
      });
    }
  }
}
