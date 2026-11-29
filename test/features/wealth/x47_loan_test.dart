// X47 (SPEC 13.7, 13.16; SCREENS X47): one loan.
//
// Appendix A: $8,400 left at 7% fixed, EMI $420 on the 30th, 58% paid off. The
// next payments follow the exact schedule: 30 Oct principal 371, interest 49,
// left 8,029 and the rows below.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/wealth/owe_models.dart';
import 'package:contour/features/wealth/x47_loan.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LoanOwe _loan({int? left = 840000}) => LoanOwe(
      id: 'loan',
      name: 'Car loan',
      institution: 'City Auto Finance',
      leftMinor: left,
      borrowedMinor: 2000000,
      emiMinor: 42000,
      emiDay: 30,
      rateText: '0.07',
      rateType: 'fixed',
      payingAccountName: 'Checking',
      payingAccountId: 'checking',
      prepayment: '2% fee',
    );

final class FakeOweGateway implements OweGateway {
  FakeOweGateway(this.current);

  final LoanOwe? current;

  @override
  Future<OweView> load() async => throw UnimplementedError();

  @override
  Future<LoanOwe?> loadLoan(String id) async => current;

  @override
  Future<CardDetailView?> loadCard(String id) async => null;
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, LoanOwe? loan) async {
  await tester.binding.setSurfaceSize(const Size(600, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X47Loan(
        gateway: FakeOweGateway(loan),
        loanId: 'loan',
        today: LocalDate(2026, 10, 13),
        loan: loan,
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the left amount, the gauge and the next payments are shown',
      (tester) async {
    await _pump(tester, _loan());

    expect(find.text('Car loan'), findsWidgets);
    expect(find.text('City Auto Finance'), findsOneWidget);
    expect(find.text('LEFT TO PAY · CAR LOAN'), findsOneWidget);
    expect(find.text('8,400'), findsWidgets);
    expect(
      find.text(r'22 EMIs of $420. Last one in Jul 2028.'),
      findsOneWidget,
    );
    expect(find.text('58% paid off'), findsOneWidget);
    expect(find.text('7% a year'), findsOneWidget);
    expect(find.text(r'2% fee'), findsOneWidget);
    expect(find.text('Next payments'), findsOneWidget);
    expect(find.text('LEFT AFTER EACH'), findsOneWidget);
    expect(find.text('30 Oct'), findsOneWidget);
    expect(find.text(r'Principal $371 · interest $49'), findsOneWidget);
    expect(find.text(r'$8,029'), findsOneWidget);
    expect(find.text('30 Nov'), findsOneWidget);
    expect(find.text(r'Principal $373.16 · interest $46.84'), findsOneWidget);
    expect(find.text('Paid from'), findsOneWidget);
    expect(find.text('Full schedule'), findsOneWidget);
    expect(find.text('22 EMIs'), findsOneWidget);
  });

  testWidgets('a loan that never clears says so', (tester) async {
    await _pump(
      tester,
      const LoanOwe(
        id: 'loan',
        name: 'Tiny EMI',
        leftMinor: 840000,
        borrowedMinor: 2000000,
        emiMinor: 1000,
        emiDay: 30,
        rateText: '0.07',
        rateType: 'fixed',
      ),
    );

    expect(
      find.text('The EMI does not cover the monthly interest.'),
      findsOneWidget,
    );
    expect(find.text('Next payments'), findsNothing);
  });

  testWidgets('an unavailable loan says so', (tester) async {
    await _pump(tester, null);

    expect(
      find.text('This loan is not available in this build.'),
      findsOneWidget,
    );
  });
}
