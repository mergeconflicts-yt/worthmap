// C04 (SPEC 4.5, 9.4; DECISIONS `C04-SCOPE`): the recorded-event rules.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/event_draft.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;
final LocalDate _today = LocalDate(2026, 12, 2);

InvestmentEventDraft _draft({
  InvestmentEventType type = InvestmentEventType.buy,
  String accountId = 'a1',
  String securityId = 's1',
  LocalDate? date,
  Decimal? quantity,
  Decimal? price,
  Money? amount,
  Money? fee,
  Money? tax,
}) =>
    InvestmentEventDraft(
      type: type,
      accountId: accountId,
      securityId: securityId,
      currency: _usd,
      date: date ?? LocalDate(2026, 11, 20),
      quantity: quantity ?? Decimal.one,
      price: price ?? Decimal.fromInt(100),
      amount: amount,
      fee: fee,
      tax: tax,
    );

InvestmentEventCheck _check(
  InvestmentEventDraft draft, {
  Decimal? held,
}) =>
    checkInvestmentEvent(
      draft: draft,
      today: _today,
      heldOnDate: held ?? Decimal.fromInt(200),
    );

void main() {
  group('the draft checks', () {
    test('a complete buy passes', () {
      expect(_check(_draft()).isValid, isTrue);
    });

    test('a complete sell within the held shares passes', () {
      final draft = _draft(
        type: InvestmentEventType.sell,
        quantity: Decimal.fromInt(10),
      );
      final check = _check(draft, held: Decimal.fromInt(10));
      expect(check.isValid, isTrue);
      expect(check.heldOnDate, Decimal.fromInt(10));
    });

    test('a sell above the held shares is refused', () {
      final draft = _draft(
        type: InvestmentEventType.sell,
        quantity: Decimal.fromInt(11),
      );
      expect(
        _check(draft, held: Decimal.fromInt(10)).problem,
        InvestmentEventProblem.sellAboveHeld,
      );
    });

    test('a sell of every held share passes', () {
      final draft = _draft(
        type: InvestmentEventType.sell,
        quantity: Decimal.fromInt(10),
      );
      expect(_check(draft, held: Decimal.fromInt(10)).isValid, isTrue);
    });

    test('a missing account is refused', () {
      expect(
        _check(_draft(accountId: '  ')).problem,
        InvestmentEventProblem.missingAccount,
      );
    });

    test('a missing security is refused', () {
      expect(
        _check(_draft(securityId: '')).problem,
        InvestmentEventProblem.missingSecurity,
      );
    });

    test('a future date is refused', () {
      expect(
        _check(_draft(date: LocalDate(2026, 12, 3))).problem,
        InvestmentEventProblem.futureDate,
      );
    });

    test('today is allowed', () {
      expect(_check(_draft(date: _today)).isValid, isTrue);
    });

    test('a zero quantity is refused', () {
      expect(
        _check(_draft(quantity: Decimal.zero)).problem,
        InvestmentEventProblem.quantityNotPositive,
      );
    });

    test('a zero price is refused', () {
      expect(
        _check(_draft(price: Decimal.zero)).problem,
        InvestmentEventProblem.priceNotPositive,
      );
    });

    test('a negative fee or tax is refused', () {
      expect(
        _check(_draft(fee: Money.fromMinor(-1, _usd))).problem,
        InvestmentEventProblem.negativeFee,
      );
      expect(
        _check(_draft(tax: Money.fromMinor(-1, _usd))).problem,
        InvestmentEventProblem.negativeTax,
      );
    });

    test('a sale whose fees exceed the gross is refused', () {
      final draft = _draft(
        type: InvestmentEventType.sell,
        quantity: Decimal.one,
        price: Decimal.fromInt(10),
        fee: Money.fromMinor(1001, _usd),
      );
      expect(
        _check(draft).problem,
        InvestmentEventProblem.feesAboveProceeds,
      );
    });

    test('a zero or missing dividend amount is refused', () {
      final zero = _draft(
        type: InvestmentEventType.dividend,
        quantity: Decimal.zero,
        amount: Money.zero(_usd),
      );
      expect(
        _check(zero).problem,
        InvestmentEventProblem.amountNotPositive,
      );

      final missing = _draft(
        type: InvestmentEventType.dividend,
        quantity: Decimal.zero,
      );
      expect(
        _check(missing).problem,
        InvestmentEventProblem.amountNotPositive,
      );
    });

    test('a dividend tax above the amount is refused', () {
      final draft = _draft(
        type: InvestmentEventType.dividend,
        quantity: Decimal.zero,
        amount: Money.fromMinor(1000, _usd),
        tax: Money.fromMinor(1001, _usd),
      );
      expect(
        _check(draft).problem,
        InvestmentEventProblem.taxAboveAmount,
      );
    });
  });

  group('the cash amounts', () {
    test('a buy pays gross plus fee and tax', () {
      final draft = _draft(
        quantity: Decimal.fromInt(2),
        price: Decimal.fromInt(50),
        fee: Money.fromMinor(100, _usd),
        tax: Money.fromMinor(50, _usd),
      );
      expect(draft.grossProceeds, Money.fromMinor(10000, _usd));
      expect(draft.buyCashOut, Money.fromMinor(10150, _usd));
      expect(draft.cashEffect, Money.fromMinor(-10150, _usd));
    });

    test('a sell receives gross less fee and tax', () {
      final draft = _draft(
        type: InvestmentEventType.sell,
        quantity: Decimal.fromInt(4),
        price: Decimal.fromInt(25),
        fee: Money.fromMinor(100, _usd),
        tax: Money.fromMinor(50, _usd),
      );
      expect(draft.sellCashIn, Money.fromMinor(9850, _usd));
      expect(draft.cashEffect, Money.fromMinor(9850, _usd));
    });

    test('a dividend receives the amount less withholding tax', () {
      final draft = _draft(
        type: InvestmentEventType.dividend,
        quantity: Decimal.zero,
        amount: Money.fromMinor(5000, _usd),
        tax: Money.fromMinor(750, _usd),
      );
      expect(draft.dividendCashIn, Money.fromMinor(4250, _usd));
      expect(draft.cashEffect, Money.fromMinor(4250, _usd));
    });

    test('a fractional quantity rounds once, half to even', () {
      // 3.5 × $10.01 = $35.035 → $35.04 (half to even, 3 is odd, so up).
      final draft = _draft(
        quantity: Decimal.parse('3.5'),
        price: Decimal.parse('10.01'),
      );
      expect(draft.grossProceeds, Money.fromMinor(3504, _usd));
    });

    test('an absent fee or tax is zero, never Missing', () {
      final draft = _draft();
      expect(draft.buyCashOut, Money.fromMinor(10000, _usd));
    });
  });
}
