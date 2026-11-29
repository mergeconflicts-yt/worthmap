// X46 (SPEC 6.6; SCREENS X46): What you owe.
//
// The Appendix A figures: $9,640 owed, Car loan $8,400 (58% paid off of
// $20,000) and Visa card $1,240 of $6,000. Missing is never zero.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/wealth/owe_models.dart';
import 'package:contour/features/wealth/x46_owe.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

OweView _view({bool empty = false}) => OweView(
      currencyCode: 'USD',
      today: LocalDate(2026, 10, 13),
      totalMinor: empty ? 0 : 964000,
      paymentsPerMonthMinor: empty ? 0 : 166000,
      moneyInMonthMinor: empty ? null : 820000,
      feesYearMinor: empty ? 0 : 16000,
      loans: empty
          ? const <LoanOwe>[]
          : <LoanOwe>[
              const LoanOwe(
                id: 'loan',
                name: 'Car loan',
                institution: 'City Auto Finance',
                leftMinor: 840000,
                borrowedMinor: 2000000,
                emiMinor: 42000,
                emiDay: 30,
                rateText: '0.07',
                rateType: 'fixed',
                endDate: null,
                payingAccountName: 'Checking',
              ),
            ],
      cards: empty
          ? const <CardOwe>[]
          : <CardOwe>[
              CardOwe(
                id: 'card',
                name: 'Visa card',
                institution: 'First Bank',
                balanceMinor: 124000,
                limitMinor: 600000,
                fullAmountMinor: 124000,
                minimumMinor: 4000,
                dueDate: LocalDate(2026, 10, 22),
                annualFeeMinor: 9500,
                annualFeeDate: LocalDate(2027, 2, 2),
                payingAccountName: 'Checking',
                payingAccountAfterMinor: 516500,
              ),
            ],
    );

final class FakeOweGateway implements OweGateway {
  FakeOweGateway(this.current);

  final OweView current;

  @override
  Future<OweView> load() async => current;

  @override
  Future<LoanOwe?> loadLoan(String id) async => current.loans.firstOrNull;

  @override
  Future<CardDetailView?> loadCard(String id) async => null;
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, OweView view) async {
  await tester.binding.setSurfaceSize(const Size(600, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X46Owe(
        gateway: FakeOweGateway(view),
        onBack: () {},
        view: view,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the total, the split and the debt facts are shown',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('What you owe'), findsWidgets);
    expect(find.text('Loans and cards · USD'), findsOneWidget);
    expect(find.text('WHAT YOU OWE'), findsOneWidget);
    expect(find.text('9,640'), findsOneWidget);
    expect(find.text('Car loan'), findsWidgets);
    expect(find.text('Visa card'), findsWidgets);
    expect(find.text('Payments a month'), findsOneWidget);
    expect(find.text('20% of money in'), findsOneWidget);
    expect(find.text('Interest and fees'), findsOneWidget);
    expect(find.text('2026 · fees \$160'), findsOneWidget);
    expect(find.text('Items'), findsOneWidget);
    expect(find.text('1 loan, 1 card'), findsOneWidget);
  });

  testWidgets('the loan card shows the gauge and the repayment facts',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Loans'), findsOneWidget);
    expect(find.text('58% paid off'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text(r'$420 a month · day 30'), findsOneWidget);
    expect(find.text('Rate'), findsOneWidget);
    expect(find.text('Fixed'), findsOneWidget);
    expect(find.text('7% a year'), findsOneWidget);
    expect(find.text('City Auto Finance'), findsOneWidget);
  });

  testWidgets('the card card shows the statement and the limit',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Cards'), findsOneWidget);
    expect(find.text('Full amount'), findsOneWidget);
    expect(find.text('Minimum'), findsOneWidget);
    expect(find.text('Checking after payment'), findsOneWidget);
    expect(find.text(r'$5,165'), findsOneWidget);
    expect(find.text('Due 22 Oct'), findsNWidgets(2));
    expect(
      find.text(r'Limit used · $1,240 of $6,000 · 21%'),
      findsOneWidget,
    );
    expect(find.text(r'Annual fee $95 on 2 Feb'), findsOneWidget);
  });

  testWidgets('an empty vault shows None recorded for the other type',
      (tester) async {
    await _pump(tester, _view(empty: true));

    expect(find.text('Other'), findsOneWidget);
    expect(find.text('Other money owed'), findsOneWidget);
    expect(find.text('None recorded'), findsOneWidget);
    expect(
      find.text('"None recorded" means nothing is entered.'),
      findsOneWidget,
    );
  });
}
