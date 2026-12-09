// P4-22 (SPEC 14; SCREENS X83; DECISIONS `CLOSED-G11`): the recovery screen.
//
// The screen lists snapshots, makes one, and restores one only after the
// confirmation sheet. Cancel keeps the data. The weekly toggle stores its
// choice.

import 'package:contour/app/recovery_gateway.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/settings/x83_backup.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeRecoveryGateway implements RecoveryGateway {
  FakeRecoveryGateway({required this.view});

  RecoveryView? view;
  int made = 0;
  int cancelled = 0;
  final List<String> applied = <String>[];
  bool? weekly;

  @override
  Future<RecoveryView?> load() async => view;

  @override
  Future<RecoveryFailure?> makeSnapshot() async {
    made += 1;
    final current = view;
    if (current != null) {
      view = RecoveryView(
        weekly: current.weekly,
        snapshots: <RecoverySnapshot>[
          RecoverySnapshot(
            label: 'snap-new',
            createdAt: DateTime(2026, 10, 18, 9, 2),
            bytes: 2500000,
          ),
          ...current.snapshots,
        ],
      );
    }
    return null;
  }

  @override
  Future<(RecoveryPreview?, RecoveryFailure?)> prepareRestore(
    String label,
  ) async {
    return (
      RecoveryPreview(
        label: label,
        createdAt: DateTime(2026, 10, 11, 9, 2),
        bytes: 2400000,
        accountCount: 9,
        paymentCount: 120,
      ),
      null,
    );
  }

  @override
  Future<RecoveryFailure?> applyRestore(RecoveryPreview preview) async {
    applied.add(preview.label);
    return null;
  }

  @override
  Future<void> cancelRestore(RecoveryPreview preview) async {
    cancelled += 1;
  }

  @override
  Future<void> setWeekly(bool value) async {
    weekly = value;
    final current = view;
    if (current != null) {
      view = RecoveryView(snapshots: current.snapshots, weekly: value);
    }
  }
}

RecoveryView _view({bool weekly = true}) => RecoveryView(
      weekly: weekly,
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
      ],
    );

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.home, child: child),
    );

Future<void> _size(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(600, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  testWidgets('X83 shows the last snapshot and the list', (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: FakeRecoveryGateway(view: _view()),
          onBack: () {},
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Last snapshot: Sunday, 11 Oct.'), findsOneWidget);
    expect(
      find.text('9:02 am. 2.4 MB. Encrypted. It stays on this phone.'),
      findsOneWidget,
    );
    expect(find.text('3 OF 8'), findsOneWidget);
    expect(find.text('Make a snapshot now'), findsOneWidget);
    expect(find.text('Restore a snapshot'), findsOneWidget);
  });

  testWidgets('X83 makes one snapshot', (tester) async {
    await _size(tester);
    final gateway = FakeRecoveryGateway(view: _view());
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: gateway,
          onBack: () {},
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Make a snapshot now'));
    await tester.pumpAndSettle();

    expect(gateway.made, 1);
    expect(find.text('Snapshot made.'), findsOneWidget);
  });

  testWidgets('X83 restores after the confirmation', (tester) async {
    await _size(tester);
    final gateway = FakeRecoveryGateway(view: _view());
    var restored = 0;
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: gateway,
          onBack: () {},
          onRestored: () async => restored += 1,
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Restore a snapshot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sun 11 Oct').last);
    await tester.pumpAndSettle();

    expect(
      find.text('9 accounts and 120 payments are in this snapshot.'),
      findsOneWidget,
    );
    await tester.tap(
      find.widgetWithText(AppButton, 'Restore this snapshot'),
    );
    await tester.pumpAndSettle();

    expect(gateway.applied, <String>['snap-3']);
    expect(restored, 1);
  });

  testWidgets('X83 cancel keeps the current data', (tester) async {
    await _size(tester);
    final gateway = FakeRecoveryGateway(view: _view());
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: gateway,
          onBack: () {},
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Restore a snapshot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sun 11 Oct').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(gateway.cancelled, 1);
    expect(gateway.applied, isEmpty);
  });

  testWidgets('X83 stores the weekly choice', (tester) async {
    await _size(tester);
    final gateway = FakeRecoveryGateway(view: _view());
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: gateway,
          onBack: () {},
          view: _view(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(gateway.weekly, isFalse);
  });

  testWidgets('X83 shows the unavailable state', (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        X83Backup(
          gateway: FakeRecoveryGateway(view: null),
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Recovery is not available in this build.'),
      findsOneWidget,
    );
  });
}
