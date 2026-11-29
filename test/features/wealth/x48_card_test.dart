// X48 (SPEC 6.6; SCREENS X48): one card.
//
// The Appendix A card: statement 12 Oct, full $1,240, minimum $40, due
// 22 Oct, limit $6,000 used 21%, $310 new spending, annual fee $95 on 2 Feb.
// A missing statement is Missing, never zero.

import 'package:contour/core/dates.dart';
import 'package:contour/design/design.dart';
import 'package:contour/features/wealth/owe_models.dart';
import 'package:contour/features/wealth/x48_card.dart';
import 'package:contour/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CardDetailView _view({
  bool statement = true,
  bool recent = false,
}) =>
    CardDetailView(
      today: LocalDate(2026, 10, 13),
      card: CardOwe(
        id: 'card',
        name: 'Visa card',
        institution: 'First Bank',
        balanceMinor: 124000,
        limitMinor: 600000,
        fullAmountMinor: statement ? 124000 : null,
        minimumMinor: statement ? 4000 : null,
        dueDate: statement ? LocalDate(2026, 10, 22) : null,
        statementCloseDate: statement ? LocalDate(2026, 10, 12) : null,
        newSpendingMinor: statement ? 31000 : null,
        feesYearMinor: 0,
        annualFeeMinor: 9500,
        annualFeeDate: LocalDate(2027, 2, 2),
        payingAccountName: 'Checking',
        payingAccountId: 'checking',
        payingAccountAfterMinor: 516500,
      ),
      recent: recent
          ? <CardRecentPayment>[
              CardRecentPayment(
                id: 'p1',
                date: LocalDate(2026, 10, 12),
                amountMinor: -1820,
                currencyCode: 'USD',
                merchantName: 'Uber',
                categoryName: 'Transport',
              ),
            ]
          : const <CardRecentPayment>[],
    );

final class FakeOweGateway implements OweGateway {
  FakeOweGateway(this.current);

  final CardDetailView? current;

  @override
  Future<OweView> load() async => throw UnimplementedError();

  @override
  Future<LoanOwe?> loadLoan(String id) async => null;

  @override
  Future<CardDetailView?> loadCard(String id) async => current;
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SectionScope(section: Section.wealth, child: child),
    );

Future<void> _pump(WidgetTester tester, CardDetailView? view) async {
  await tester.binding.setSurfaceSize(const Size(600, 3800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    _wrap(
      X48Card(
        gateway: FakeOweGateway(view),
        cardId: 'card',
        today: LocalDate(2026, 10, 13),
        view: view,
        onBack: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the statement, the paying account and the limit are shown',
      (tester) async {
    await _pump(tester, _view());

    expect(find.text('Visa card'), findsOneWidget);
    expect(find.text('First Bank'), findsOneWidget);
    expect(find.text('VISA CARD · DUE 22 OCT'), findsOneWidget);
    expect(find.text('1,240'), findsOneWidget);
    expect(
      find.text(r'Full amount $1,240. minimum $40. Due in 9 days'),
      findsOneWidget,
    );
    expect(find.text('Statement 12 Oct'), findsOneWidget);
    expect(find.text('Due 22 Oct'), findsWidgets);
    expect(find.text('Checking after payment'), findsOneWidget);
    expect(find.text(r'$5,165'), findsOneWidget);
    expect(find.text('Limit used'), findsOneWidget);
    expect(find.text('21%'), findsOneWidget);
    expect(find.text(r'$1,240 of $6,000'), findsOneWidget);
    expect(
      find.text(r'New spending since the statement: $310'),
      findsOneWidget,
    );
    expect(find.text(r'$4,760 left'), findsOneWidget);
    expect(find.text('Statement closes'), findsOneWidget);
    expect(find.text('12 Nov 2026'), findsOneWidget);
    expect(find.text('Interest and fees'), findsOneWidget);
    expect(find.text('Annual fee'), findsOneWidget);
    expect(find.text(r'On 2 Feb'), findsOneWidget);
    expect(find.text('Instalment plans'), findsOneWidget);
    expect(find.text('Pay this card'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('a card without a statement shows Missing, never zero',
      (tester) async {
    await _pump(tester, _view(statement: false));

    expect(find.text('Missing'), findsWidgets);
    expect(find.text('No statement'), findsWidgets);
    expect(find.text('No statement is recorded.'), findsOneWidget);
  });

  testWidgets('the recent charges and All payments are shown', (tester) async {
    await _pump(tester, _view(recent: true));

    expect(find.text('Uber'), findsOneWidget);
    expect(find.text('12 Oct · Transport'), findsOneWidget);
    expect(find.text(r'−$18.20'), findsOneWidget);
    expect(find.text('All payments'), findsOneWidget);
  });

  testWidgets('an unavailable card says so', (tester) async {
    await _pump(tester, null);

    expect(
      find.text('This card is not available in this build.'),
      findsOneWidget,
    );
  });
}
