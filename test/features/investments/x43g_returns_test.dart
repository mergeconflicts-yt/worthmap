// X43g (SPEC 4.5, 13.12; SCREENS X43g): Returns.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:contour/features/investments/returns_models.dart';
import 'package:contour/features/investments/x43g_returns.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Percent _points(String value) => Percent.fromPoints(Decimal.parse(value));

ReturnsResult _result({
  String? money,
  String? annual,
  String? total,
  bool xirr = true,
  bool missing = false,
}) {
  return ReturnsResult(
    start: LocalDate(2025, 1, 1),
    end: LocalDate(2026, 1, 1),
    currency: _usd,
    days: xirr ? 365 : 30,
    cumulativeTwr: missing || total == null
        ? const MissingReturn(ReturnMissingReason.openingValue)
        : AvailableReturn(_points(total)),
    annualisedTwr: annual == null
        ? const NotAvailableReturn(ReturnNotAvailableReason.periodUnderOneYear)
        : AvailableReturn(_points(annual)),
    moneyWeighted: missing || money == null
        ? const MissingReturn(ReturnMissingReason.openingValue)
        : AvailableReturn(_points(money)),
    moneyWeightedBasis:
        xirr ? MoneyWeightedBasis.xirr : MoneyWeightedBasis.periodReturn,
  );
}

ReturnsView _view() => ReturnsView(
      currency: _usd,
      rows: <ReturnsRow>[
        ReturnsRow(
          period: ReturnsPeriod.oneMonth,
          result: _result(
            money: '4.1',
            total: '4.7',
            xirr: false,
          ),
        ),
        ReturnsRow(
          period: ReturnsPeriod.oneYear,
          result: _result(money: '16.9', annual: '18.6', total: '18.6'),
        ),
        ReturnsRow(
          period: ReturnsPeriod.threeYears,
          result: _result(money: '11.2', annual: '11.8', total: '39.8'),
        ),
        const ReturnsRow(period: ReturnsPeriod.fiveYears),
        const ReturnsRow(period: ReturnsPeriod.all),
      ],
    );

Future<void> _pump(WidgetTester tester, ReturnsView view) async {
  await tester.binding.setSurfaceSize(const Size(420, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _app(
      X43gReturns(
        gateway: const UnavailableReturnsGateway(),
        view: view,
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the hero shows the selected period and the two measures',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('+16.9%'), findsOneWidget);
    expect(find.text('A year, XIRR.'), findsOneWidget);
    expect(find.text('+16.9% a year'), findsOneWidget);
    expect(find.text('+18.6% a year'), findsOneWidget);
    expect(find.text('+18.6% total'), findsOneWidget);
    expect(find.text('+39.8% total'), findsOneWidget);
    expect(
      find.text(
        'A period needs a recorded value at its start and end. '
        'Missing is never 0%.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a period under one year says "for the period, not XIRR"',
      (tester) async {
    await _pump(tester, _view());

    await tester.tap(find.text('1M').first);
    await tester.pumpAndSettle();

    expect(find.text('+4.1%'), findsOneWidget);
    expect(find.text('For the period, not XIRR.'), findsOneWidget);
    expect(find.text('+4.1% for the period'), findsOneWidget);
  });

  testWidgets('an empty view shows Missing, never 0%', (tester) async {
    await _pump(tester, ReturnsView.empty(_usd));

    expect(find.text('Missing'), findsWidgets);
    expect(find.text('+0.0%'), findsNothing);
    expect(find.text('0.0%'), findsNothing);
  });

  testWidgets('Back calls the caller', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var back = 0;
    await tester.pumpWidget(
      _app(
        X43gReturns(
          gateway: const UnavailableReturnsGateway(),
          view: _view(),
          onBack: () => back += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AppIconButton).first);
    await tester.pumpAndSettle();

    expect(back, 1);
  });
}
