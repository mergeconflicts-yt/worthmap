// P4-23 (SPEC 17.1; SPEC Appendix A): the printed sample totals.
//
// One place holds the Appendix A numbers and proves their arithmetic. The
// screen and gateway tests named in `docs/PHASE4_ACCEPTANCE.md` check each
// number where it is shown.

import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Money _usd(int minor) => Money.fromMinor(minor, Currency.usd);

void main() {
  test('the Appendix A position totals add up', () {
    final checking = _usd(645000);
    final savings = _usd(1500000);
    final investments = _usd(12980026);
    final pension = _usd(2393400);
    final deposit = _usd(1027800);
    final car = _usd(1200000);
    final loan = _usd(840000);
    final card = _usd(124000);

    final own = checking + savings + investments + pension + deposit + car;
    final owe = loan + card;

    expect(own.minor, 19746226);
    expect(owe.minor, 964000);
    expect((own - owe).minor, 18782226);
    expect((checking + savings).minor, 2145000);
  });

  test('the Appendix A main numbers add up', () {
    final cash = _usd(2145000);
    final due = _usd(241500);
    final moneyIn = _usd(820000);
    final spent = _usd(432000);
    final kept = moneyIn - spent;
    final limit = _usd(520000);

    expect((cash - due).minor, 1903500);
    expect(kept.minor, 388000);
    expect(limit.minor, 520000);

    final share = Percent.fromFraction(
      (Decimal.fromInt(kept.minor) / Decimal.fromInt(moneyIn.minor))
          .toDecimal(scaleOnInfinitePrecision: 12),
    );
    expect(share.value.toStringAsFixed(1), '47.3');
  });

  test('the Appendix A investment totals add up', () {
    final value = _usd(12980026);
    final invested = _usd(9820000);
    final realisedThisYear = _usd(214000);
    final dividendsExpected = _usd(24500);

    expect((value - invested).minor, 3160026);
    expect(realisedThisYear.minor, 214000);
    expect(dividendsExpected.minor, 24500);
  });

  test('the Appendix A attribution adds up', () {
    final kept = _usd(426000);
    final markets = _usd(178000);
    final currency = _usd(-55000);
    final values = _usd(0);

    expect((kept + markets + currency + values).minor, 549000);
  });

  test('the Appendix A forecast and expected items add up', () {
    final opening = _usd(645000);
    final due = _usd(241500);
    final lowest = opening - due;
    final unvested = _usd(3159500);
    final owedToYou = _usd(264000);
    final dividends = _usd(24500);

    expect(lowest.minor, 403500);
    expect((unvested + owedToYou + dividends).minor, 3448000);
  });
}
