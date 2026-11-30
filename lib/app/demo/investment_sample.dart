// Appendix A portfolio (SPEC 4.5, 6.7; SCREENS X43): the synthetic demo
// holdings, their trades, the local quotes and the two FX pairs.
//
// The demo shows the Appendix A cut-off: 12 positions worth $129,800.26, cost
// basis $98,200 (with the $6,000 cash in brokerage), NVDA 158 shares and the
// 2026 sales that give +$2,140 realised. Quotes are dated today and the
// previous close, so the X43 today's change is real. Purchase FX rates (INR
// 130, TWD 30 per USD) give the Appendix A cost basis; today's rates (INR 84,
// TWD 32) give the values. Synthetic data only (PF-01).
//
// The holding rows are one per security in the brokerage account. VXUS is sold
// and has no quote; it stays in the ledger for its realised gain.

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/db/db.dart';
import '../../data/repositories/investments.dart';
import '../../data/repositories/prices.dart';
import '../../data/repositories/write_plan.dart';
import '../../domain/periods/period_math.dart';
import '../../features/investments/portfolio_models.dart';

final class InvestmentSample {
  const InvestmentSample._();

  static Future<void> seed({
    required AppDatabase db,
    required InvestmentRepository investments,
    required PriceRepository prices,
    required String brokerageId,
    required String Function() newId,
    required int nowMs,
    required LocalDate today,
    required Future<void> Function(
      WritePlan plan,
      String commandType,
      String formType,
      String resultJson,
    ) run,
  }) async {
    for (final code in <String>['INR', 'TWD']) {
      await db.customStatement(
        'INSERT OR IGNORE INTO currencies (code, minor_digits) VALUES (?, 2)',
        [code],
      );
    }

    // A committed operation for the synthetic events (the schema requires one).
    final operation = newId();
    await db.customStatement(
      'INSERT INTO operation_intents (operation_id, command_type, '
      'payload_digest, payload_version, draft_id, submitted_at, state, '
      "state_version) VALUES (?, 'investment.seed', randomblob(32), 1, NULL, "
      "0, 'committed', 1)",
      [operation],
    );
    await db.customStatement(
      'INSERT INTO operation_receipts (operation_id, commit_sequence, '
      "committed_at, result_version, result_json) VALUES (?, 1000, 0, 1, '{}')",
      [operation],
    );

    Future<String> event(String date) async {
      final id = newId();
      await db.customStatement(
        'INSERT INTO financial_events (id, created_at, updated_at, deleted_at, '
        'revision, event_type, date, operation_id, supersedes_event_id) '
        "VALUES (?, ?, ?, NULL, 1, 'investment', ?, ?, NULL)",
        [id, nowMs, nowMs, date, operation],
      );
      return id;
    }

    Future<String> security({
      required String id,
      required String symbol,
      required String name,
      required String exchange,
      required String currency,
      required String type,
      required String assetClass,
      String? sector,
    }) async {
      await run(
        investments.planCreateSecurity(
          id: id,
          symbol: symbol,
          exchange: exchange,
          name: name,
          currency: currency,
          type: type,
          assetClass: assetClass,
          sector: sector,
        ),
        'investment.seed',
        'investment',
        '{"v":1}',
      );
      return id;
    }

    Future<String> holding(String securityId, String holdingId) async {
      await run(
        investments.planCreateHolding(
          id: holdingId,
          accountId: brokerageId,
          securityId: securityId,
        ),
        'investment.seed',
        'investment',
        '{"v":1}',
      );
      return holdingId;
    }

    Future<void> trade({
      required String holdingId,
      required String date,
      required String type,
      required String quantity,
      required String currency,
      String? price,
      int? feeMinor,
    }) async {
      await run(
        investments.planSaveTransaction(
          id: newId(),
          holdingId: holdingId,
          eventId: await event(date),
          date: date,
          type: type,
          quantityDecimal: quantity,
          currency: currency,
          priceDecimal: price,
          feeMinor: feeMinor,
        ),
        'investment.seed',
        'investment',
        '{"v":1}',
      );
    }

    Future<void> quote({
      required String securityId,
      required String currency,
      required String date,
      required String price,
    }) async {
      await run(
        prices.planSaveManualQuote(
          id: newId(),
          securityId: securityId,
          date: date,
          priceDecimal: price,
          currency: currency,
        ),
        'price.seed',
        'price',
        '{"v":1}',
      );
    }

    Future<void> fx({
      required String quote,
      required String date,
      required String rate,
    }) async {
      await run(
        prices.planSaveFxRate(
          id: newId(),
          baseCurrency: 'USD',
          quoteCurrency: quote,
          date: date,
          rateDecimal: rate,
        ),
        'price.seed',
        'price',
        '{"v":1}',
      );
    }

    final yesterday = addDays(today, -1).toString();
    final todayText = today.toString();

    /// One holding with the purchase, the optional sale and the two closes.
    Future<void> add({
      required String symbol,
      required String name,
      required String exchange,
      required String currency,
      required String type,
      required String assetClass,
      required String quantity,
      required String buyDate,
      required String buyPrice,
      int? buyFeeMinor,
      String? sellDate,
      String? sellQuantity,
      String? sellPrice,
      int? sellFeeMinor,
      String? todayPrice,
      String? previousPrice,
      String? sector,
    }) async {
      final securityId = await security(
        id: newId(),
        symbol: symbol,
        name: name,
        exchange: exchange,
        currency: currency,
        type: type,
        assetClass: assetClass,
        sector: sector,
      );
      final holdingId = await holding(securityId, newId());
      await trade(
        holdingId: holdingId,
        date: buyDate,
        type: 'buy',
        quantity: quantity,
        currency: currency,
        price: buyPrice,
        feeMinor: buyFeeMinor,
      );
      if (sellDate != null && sellQuantity != null && sellPrice != null) {
        await trade(
          holdingId: holdingId,
          date: sellDate,
          type: 'sell',
          quantity: sellQuantity,
          currency: currency,
          price: sellPrice,
          feeMinor: sellFeeMinor,
        );
      }
      if (todayPrice != null) {
        await quote(
          securityId: securityId,
          currency: currency,
          date: todayText,
          price: todayPrice,
        );
        await quote(
          securityId: securityId,
          currency: currency,
          date: yesterday,
          price: previousPrice ?? todayPrice,
        );
      }
    }

    // US holdings.
    await add(
      symbol: 'VTI',
      name: 'Vanguard Total Stock Market ETF',
      exchange: 'US',
      currency: 'USD',
      type: 'etf',
      assetClass: 'equityEtfs',
      quantity: '125',
      buyDate: '2023-10-02',
      buyPrice: '216.00',
      todayPrice: '304.00',
      previousPrice: '303.22',
    );
    await add(
      symbol: 'NVDA',
      name: 'NVIDIA Corporation',
      exchange: 'US',
      currency: 'USD',
      type: 'stock',
      assetClass: 'stocks',
      sector: 'Technology',
      quantity: '158',
      buyDate: '2024-02-15',
      buyPrice: '138.60',
      buyFeeMinor: 120,
      todayPrice: '197.47',
      previousPrice: '195.30',
    );
    await add(
      symbol: 'BND',
      name: 'Vanguard Total Bond Market ETF',
      exchange: 'US',
      currency: 'USD',
      type: 'etf',
      assetClass: 'bonds',
      quantity: '200',
      buyDate: '2024-01-10',
      buyPrice: '78.00',
      todayPrice: '75.00',
      previousPrice: '74.93',
    );
    await add(
      symbol: 'AAPL',
      name: 'Apple Inc.',
      exchange: 'US',
      currency: 'USD',
      type: 'stock',
      assetClass: 'stocks',
      sector: 'Technology',
      quantity: '40',
      buyDate: '2023-11-20',
      buyPrice: '140.62',
      buyFeeMinor: 20,
      sellDate: '2026-05-12',
      sellQuantity: '8',
      sellPrice: '342.00',
      sellFeeMinor: 100,
      todayPrice: '237.50',
      previousPrice: '236.56',
    );
    await add(
      symbol: 'GLD',
      name: 'SPDR Gold Shares',
      exchange: 'US',
      currency: 'USD',
      type: 'etf',
      assetClass: 'gold',
      quantity: '16',
      buyDate: '2023-12-01',
      buyPrice: '256.20',
      buyFeeMinor: 80,
      todayPrice: '300.00',
      previousPrice: '300.88',
    );
    await add(
      symbol: 'JPM',
      name: 'JPMorgan Chase & Co.',
      exchange: 'US',
      currency: 'USD',
      type: 'stock',
      assetClass: 'stocks',
      sector: 'Financials',
      quantity: '10',
      buyDate: '2024-04-02',
      buyPrice: '180.00',
      todayPrice: '260.00',
      previousPrice: '261.00',
    );
    await add(
      symbol: 'JNJ',
      name: 'Johnson & Johnson',
      exchange: 'US',
      currency: 'USD',
      type: 'stock',
      assetClass: 'stocks',
      sector: 'Health care',
      quantity: '15',
      buyDate: '2024-02-01',
      buyPrice: '146.60',
      buyFeeMinor: 100,
      todayPrice: '160.00',
      previousPrice: '159.67',
    );
    // VXUS: bought and sold whole.
    await add(
      symbol: 'VXUS',
      name: 'Vanguard Total International Stock ETF',
      exchange: 'US',
      currency: 'USD',
      type: 'etf',
      assetClass: 'equityEtfs',
      quantity: '100',
      buyDate: '2024-03-01',
      buyPrice: '50.00',
      sellDate: '2026-04-20',
      sellQuantity: '100',
      sellPrice: '55.30',
    );

    // India (INR 130 per USD at purchase).
    await add(
      symbol: 'FLEXI',
      name: 'Flexi Cap Fund, direct',
      exchange: 'NSE',
      currency: 'INR',
      type: 'fund',
      assetClass: 'mutualFunds',
      quantity: '8820',
      buyDate: '2023-11-01',
      buyPrice: '76.64',
      buyFeeMinor: 3500,
      todayPrice: '80.00',
      previousPrice: '79.84',
    );
    await add(
      symbol: 'NIFTY',
      name: 'Nifty 50 ETF',
      exchange: 'NSE',
      currency: 'INR',
      type: 'etf',
      assetClass: 'equityEtfs',
      quantity: '1260',
      buyDate: '2024-06-03',
      buyPrice: '350.79',
      buyFeeMinor: 460,
      todayPrice: '280.00',
      previousPrice: '279.13',
    );

    // Taiwan (TWD 30 per USD at purchase).
    await add(
      symbol: '0050',
      name: 'Taiwan 50 ETF',
      exchange: 'TWSE',
      currency: 'TWD',
      type: 'etf',
      assetClass: 'equityEtfs',
      quantity: '1000',
      buyDate: '2024-05-06',
      buyPrice: '117.00',
      todayPrice: '192.00',
      previousPrice: '191.04',
    );
    await add(
      symbol: 'TSMC',
      name: 'Taiwan Semiconductor',
      exchange: 'TWSE',
      currency: 'TWD',
      type: 'stock',
      assetClass: 'stocks',
      sector: 'Technology',
      quantity: '100',
      buyDate: '2023-12-11',
      buyPrice: '780.00',
      todayPrice: '1152.00',
      previousPrice: '1144.00',
    );

    // Purchase-date rates and today's rates.
    await fx(quote: 'INR', date: '2023-11-01', rate: '130.00');
    await fx(quote: 'INR', date: '2024-06-03', rate: '130.00');
    await fx(quote: 'INR', date: todayText, rate: '84.00');
    await fx(quote: 'TWD', date: '2023-12-11', rate: '30.00');
    await fx(quote: 'TWD', date: '2024-05-06', rate: '30.00');
    await fx(quote: 'TWD', date: todayText, rate: '32.00');
  }

  /// The synthetic 1D session behind the X43 hero line: 9:30 AM to 4:00 PM,
  /// ending on the Appendix A value $129,800.26 (DECISIONS
  /// `P4-DEMO-PORTFOLIO`). Demo only; the release path records no session.
  static List<PortfolioPoint> heroSeries() {
    const usd = Currency.usd;
    PortfolioPoint point(String label, int minor) =>
        PortfolioPoint(label: label, amount: Money.fromMinor(minor, usd));
    return <PortfolioPoint>[
      point('9:30 AM', 12925026),
      point('10:30 AM', 12938026),
      point('11:30 AM', 12931026),
      point('12:30 PM', 12952026),
      point('1:30 PM', 12947026),
      point('2:30 PM', 12964026),
      point('3:30 PM', 12972026),
      point('4:00 PM', 12980026),
    ];
  }
}
