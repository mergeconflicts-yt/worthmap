// P29 demo menu: every screen built so far opens from one debug index.
import 'package:contour/app/app.dart';
import 'package:contour/app/composition/app_composition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('every demo menu row opens a screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = await AppComposition.build();
    await tester.pumpWidget(ContourApp(router: router));
    await tester.pumpAndSettle();

    GoRouter.of(tester.element(find.byType(Navigator))).go('/dev/gallery');
    await tester.pumpAndSettle();

    final labels = <String>[
      'Spending',
      'Add a payment',
      'All payments',
      'Where it goes',
      'Money in',
      'Budget',
      'Repeating',
      'Categories and rules',
      'Activity history',
      'Net worth',
      'Investments',
      'Offline prices',
      'What you owe',
      'Shares from work',
      'Add',
      'Plan',
      'Cash flow',
      'Inbox',
      'Import',
      'Settings',
      'Privacy and network',
      'Home',
    ];
    for (final label in labels) {
      final row = find.text(label).first;
      expect(row, findsOneWidget, reason: '$label is missing from the menu');
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$label threw');
      GoRouter.of(tester.element(find.byType(Navigator))).go('/dev/gallery');
      await tester.pumpAndSettle();
    }
  });
}
