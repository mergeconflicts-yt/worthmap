// X46: an in-memory What you owe read for the screen and golden tests.
import 'package:contour/core/dates.dart';
import 'package:contour/features/wealth/owe_models.dart';

/// The Appendix A debts: Car loan $8,400 and Visa card $1,240.
OweView oweGoldenView() => OweView(
      currencyCode: 'USD',
      today: LocalDate(2026, 10, 13),
      totalMinor: 964000,
      paymentsPerMonthMinor: 166000,
      moneyInMonthMinor: 820000,
      feesYearMinor: 16000,
      loans: <LoanOwe>[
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
      cards: <CardOwe>[
        CardOwe(
          id: 'card',
          name: 'Visa card',
          institution: 'First Bank',
          balanceMinor: 124000,
          limitMinor: 600000,
          fullAmountMinor: 124000,
          minimumMinor: 4000,
          dueDate: LocalDate(2026, 10, 22),
          statementCloseDate: LocalDate(2026, 10, 12),
          newSpendingMinor: 31000,
          feesYearMinor: 0,
          annualFeeMinor: 9500,
          annualFeeDate: LocalDate(2027, 2, 2),
          payingAccountName: 'Checking',
          payingAccountAfterMinor: 516500,
        ),
      ],
    );
