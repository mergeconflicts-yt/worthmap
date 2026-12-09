// X42b (SPEC 6.6, 9.2): the gold and silver form.
//
// The value preview uses the same projection as the account detail. A missing
// price shows Missing, never zero. Save is blocked while a required field is
// absent.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/accounts/account_models.dart';
import 'package:contour/features/accounts/precious_metal_setup_controller.dart';
import 'package:contour/features/accounts/x42b_precious_metal_editor.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Gateway implements PreciousMetalGateway {
  PreciousMetalSetup? saved;

  @override
  Future<AccountSummary> createPreciousMetal(
    PreciousMetalSetup setup,
  ) async {
    saved = setup;
    return AccountSummary(
      id: 'metal',
      name: setup.name,
      kind: AccountKind.preciousMetal,
      currencyCode: setup.currencyCode,
      balanceMinor: 69930,
    );
  }
}

PreciousMetalSetupController _draft({
  bool withPrice = true,
}) {
  final controller = PreciousMetalSetupController(
    gateway: _Gateway(),
    today: LocalDate(2026, 10, 13),
  )
    ..setName('Gold')
    ..setWeight('10')
    ..setPurity('0.999');
  if (withPrice) {
    controller.setPrice('70');
  }
  return controller;
}

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _size(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(600, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  testWidgets('the form shows the value from weight, purity and price',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        X42bPreciousMetalEditor(
          gateway: _Gateway(),
          today: LocalDate(2026, 10, 13),
          onClose: () {},
          onSaved: (_) {},
          controller: _draft(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('\$699.30 Est.'), findsOneWidget);
    expect(find.text('Save gold or silver'), findsOneWidget);
  });

  testWidgets('a missing price shows Missing', (tester) async {
    await _size(tester);
    await tester.pumpWidget(
      _app(
        X42bPreciousMetalEditor(
          gateway: _Gateway(),
          today: LocalDate(2026, 10, 13),
          onClose: () {},
          onSaved: (_) {},
          controller: _draft(withPrice: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Missing'), findsOneWidget);
  });

  testWidgets('Save sends the weight, unit and purity', (tester) async {
    await _size(tester);
    final gateway = _Gateway();
    final controller = PreciousMetalSetupController(
      gateway: gateway,
      today: LocalDate(2026, 10, 13),
    )
      ..setName('Gold')
      ..setWeight('10')
      ..setPurity('0.999')
      ..setPrice('70');
    await tester.pumpWidget(
      _app(
        X42bPreciousMetalEditor(
          gateway: gateway,
          today: LocalDate(2026, 10, 13),
          onClose: () {},
          onSaved: (_) {},
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save gold or silver'));
    await tester.pumpAndSettle();

    expect(gateway.saved, isNotNull);
    expect(gateway.saved!.weight, Decimal.fromInt(10));
    expect(gateway.saved!.purity, Decimal.parse('0.999'));
    expect(gateway.saved!.pricePerUnitMinor, 7000);
  });

  testWidgets('an invalid purity blocks Save', (tester) async {
    await _size(tester);
    final controller = _draft()..setPurity('1.5');
    await tester.pumpWidget(
      _app(
        X42bPreciousMetalEditor(
          gateway: _Gateway(),
          today: LocalDate(2026, 10, 13),
          onClose: () {},
          onSaved: (_) {},
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a purity above zero and up to 1.'),
      findsOneWidget,
    );
    final button = tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Save gold or silver'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('the unit sheet selects ounces', (tester) async {
    await _size(tester);
    final controller = _draft();
    await tester.pumpWidget(
      _app(
        X42bPreciousMetalEditor(
          gateway: _Gateway(),
          today: LocalDate(2026, 10, 13),
          onClose: () {},
          onSaved: (_) {},
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('g'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ounces'));
    await tester.pumpAndSettle();

    expect(controller.unit, WeightUnit.ounce);
  });
}
