// SPEC 4.1, 4.9, 12; DATABASE_DESIGN 4.5: manual quotes and FX observations.
//
// A manual quote and an FX observation are authored evidence. A correction
// adds an observation and moves the selection forward; it never rewrites the
// original row. A read returns the newest row on or before the asked date, or
// null. A missing quote or rate is never zero (SPEC 4.9).
//
// Public price quotes are written only by the market-data gateway after an
// explicit provider enablement (SYSTEM_DESIGN 11); the local path in this
// repository stays manual. Price and rate text stay exact `Decimal`; no
// formatting and no logs (AGENTS 2.6).
library;

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../db/app_database.dart';
import '../db/command_repository.dart';
import 'write_plan.dart';

/// SPEC 12: the supported quote bases.
const Set<String> _quoteBases = <String>{
  'unadjusted',
  'splitAdjusted',
  'totalReturn',
};

/// SPEC 12: the local sources.
const Set<String> _sources = <String>{'manual', 'imported'};

/// One authored manual quote.
final class ManualQuoteRow {
  const ManualQuoteRow({
    required this.id,
    required this.securityId,
    required this.date,
    required this.priceDecimal,
    required this.currency,
    required this.basis,
    required this.source,
    this.supersedesQuoteId,
  });

  final String id;
  final String securityId;

  /// The quote date as `YYYY-MM-DD`.
  final String date;

  /// The exact price text. It keeps the provider precision (SPEC 12).
  final String priceDecimal;
  final String currency;

  /// `unadjusted`, `splitAdjusted` or `totalReturn`.
  final String basis;
  final String source;
  final String? supersedesQuoteId;
}

/// One authored FX observation.
final class FxRateRow {
  const FxRateRow({
    required this.id,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.date,
    required this.rateDecimal,
    required this.source,
    this.supersedesFxId,
  });

  final String id;
  final String baseCurrency;
  final String quoteCurrency;

  /// The rate date as `YYYY-MM-DD`.
  final String date;

  /// The exact rate text: quote-currency major units per base major unit.
  final String rateDecimal;
  final String source;
  final String? supersedesFxId;
}

/// SPEC 4.1, 12: manual quote and FX reads, and their prepared writes.
final class PriceRepository {
  PriceRepository({
    required AppDatabase db,
    required DateTime Function() clockUtc,
  })  : _db = db,
        _clockUtc = clockUtc;

  final AppDatabase _db;
  final DateTime Function() _clockUtc;

  int _nowMs() => _clockUtc().millisecondsSinceEpoch;

  /// The newest live manual quote for a security, basis and date.
  ///
  /// A quote after [asOf] is never used. Null means Missing.
  Future<ManualQuoteRow?> latestManualQuote({
    required String securityId,
    required LocalDate asOf,
    String basis = 'unadjusted',
  }) async {
    _checkBasis(basis);
    final row = await _db.customSelect(
      'SELECT id, security_id, date, price_decimal, currency, basis, source, '
      'supersedes_quote_id FROM manual_quotes '
      'WHERE security_id = ? AND basis = ? AND date <= ? '
      'AND deleted_at IS NULL '
      'ORDER BY date DESC, created_at DESC, id DESC LIMIT 1',
      variables: <Variable<Object>>[
        Variable(securityId),
        Variable(basis),
        Variable(asOf.toString()),
      ],
    ).getSingleOrNull();
    return row == null ? null : _quote(row);
  }

  /// Every live manual quote for a security and basis, oldest first.
  Future<List<ManualQuoteRow>> manualQuotesFor({
    required String securityId,
    String basis = 'unadjusted',
  }) async {
    _checkBasis(basis);
    final rows = await _db.customSelect(
      'SELECT id, security_id, date, price_decimal, currency, basis, source, '
      'supersedes_quote_id FROM manual_quotes '
      'WHERE security_id = ? AND basis = ? AND deleted_at IS NULL '
      'ORDER BY date, created_at, id',
      variables: <Variable<Object>>[Variable(securityId), Variable(basis)],
    ).get();
    return <ManualQuoteRow>[for (final row in rows) _quote(row)];
  }

  /// The quote before the newest one for a security, basis and date.
  ///
  /// Used for "Today": the previous close of the same local series. Null when
  /// no earlier quote exists, so today's change stays Missing.
  Future<ManualQuoteRow?> previousManualQuote({
    required String securityId,
    required LocalDate asOf,
    String basis = 'unadjusted',
  }) async {
    _checkBasis(basis);
    final row = await _db.customSelect(
      'SELECT id, security_id, date, price_decimal, currency, basis, source, '
      'supersedes_quote_id FROM manual_quotes '
      'WHERE security_id = ? AND basis = ? AND date <= ? '
      'AND deleted_at IS NULL '
      'ORDER BY date DESC, created_at DESC, id DESC LIMIT 1 OFFSET 1',
      variables: <Variable<Object>>[
        Variable(securityId),
        Variable(basis),
        Variable(asOf.toString()),
      ],
    ).getSingleOrNull();
    return row == null ? null : _quote(row);
  }

  /// The newest live FX rate for a pair on or before [asOf].
  ///
  /// The pair is directional: a USD/EUR rate is not used for EUR/USD. Null
  /// means Missing, never a rate of one.
  Future<FxRateRow?> latestFx({
    required String baseCurrency,
    required String quoteCurrency,
    required LocalDate asOf,
  }) async {
    if (baseCurrency == quoteCurrency) {
      return null;
    }
    final row = await _db.customSelect(
      'SELECT id, base_currency, quote_currency, date, rate_decimal, source, '
      'supersedes_fx_id FROM fx_observations '
      'WHERE base_currency = ? AND quote_currency = ? AND date <= ? '
      'AND deleted_at IS NULL '
      'ORDER BY date DESC, created_at DESC, id DESC LIMIT 1',
      variables: <Variable<Object>>[
        Variable(baseCurrency),
        Variable(quoteCurrency),
        Variable(asOf.toString()),
      ],
    ).getSingleOrNull();
    return row == null ? null : _fx(row);
  }

  /// Every live FX rate for a pair, oldest first.
  Future<List<FxRateRow>> fxRatesFor({
    required String baseCurrency,
    required String quoteCurrency,
  }) async {
    final rows = await _db.customSelect(
      'SELECT id, base_currency, quote_currency, date, rate_decimal, source, '
      'supersedes_fx_id FROM fx_observations '
      'WHERE base_currency = ? AND quote_currency = ? AND deleted_at IS NULL '
      'ORDER BY date, created_at, id',
      variables: <Variable<Object>>[
        Variable(baseCurrency),
        Variable(quoteCurrency),
      ],
    ).get();
    return <FxRateRow>[for (final row in rows) _fx(row)];
  }

  /// One authored manual quote. A new row supersedes the old one by date; the
  /// original stays for history.
  WritePlan planSaveManualQuote({
    required String id,
    required String securityId,
    required String date,
    required String priceDecimal,
    required String currency,
    String basis = 'unadjusted',
    String source = 'manual',
    int? sourceIdentityId,
    String? supersedesQuoteId,
  }) {
    LocalDate.parse(date);
    _checkBasis(basis);
    _checkSource(source);
    _checkPositive(priceDecimal, 'priceDecimal');
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'securityId': securityId,
            'date': date,
            'basis': basis,
            'currency': currency,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO manual_quotes (id, created_at, updated_at, deleted_at, '
          'revision, security_id, date, price_decimal, currency, basis, '
          'source, source_identity_id, supersedes_quote_id) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            id,
            now,
            now,
            securityId,
            date,
            priceDecimal,
            currency,
            basis,
            source,
            sourceIdentityId,
            supersedesQuoteId,
          ],
        );
      },
    );
  }

  /// One authored FX observation for a directional pair.
  WritePlan planSaveFxRate({
    required String id,
    required String baseCurrency,
    required String quoteCurrency,
    required String date,
    required String rateDecimal,
    String source = 'manual',
    int? sourceIdentityId,
    String? supersedesFxId,
  }) {
    if (baseCurrency == quoteCurrency) {
      throw ArgumentError('An FX pair needs two different currencies');
    }
    LocalDate.parse(date);
    _checkSource(source);
    _checkPositive(rateDecimal, 'rateDecimal');
    final now = _nowMs();
    return WritePlan(
      changes: <ChangeLogEntry>[
        ChangeLogEntry(
          entityId: id,
          toRevision: 1,
          changeKind: 'create',
          afterJson: jsonEncode(<String, Object?>{
            'baseCurrency': baseCurrency,
            'quoteCurrency': quoteCurrency,
            'date': date,
          }),
          schemaVersion: 1,
        ),
      ],
      apply: () async {
        await _db.customStatement(
          'INSERT INTO fx_observations (id, created_at, updated_at, '
          'deleted_at, revision, base_currency, quote_currency, date, '
          'rate_decimal, source, source_identity_id, supersedes_fx_id) '
          'VALUES (?, ?, ?, NULL, 1, ?, ?, ?, ?, ?, ?, ?)',
          [
            id,
            now,
            now,
            baseCurrency,
            quoteCurrency,
            date,
            rateDecimal,
            source,
            sourceIdentityId,
            supersedesFxId,
          ],
        );
      },
    );
  }

  static ManualQuoteRow _quote(QueryRow row) => ManualQuoteRow(
        id: row.data['id'] as String,
        securityId: row.data['security_id'] as String,
        date: row.data['date'] as String,
        priceDecimal: row.data['price_decimal'] as String,
        currency: row.data['currency'] as String,
        basis: row.data['basis'] as String,
        source: row.data['source'] as String,
        supersedesQuoteId: row.data['supersedes_quote_id'] as String?,
      );

  static FxRateRow _fx(QueryRow row) => FxRateRow(
        id: row.data['id'] as String,
        baseCurrency: row.data['base_currency'] as String,
        quoteCurrency: row.data['quote_currency'] as String,
        date: row.data['date'] as String,
        rateDecimal: row.data['rate_decimal'] as String,
        source: row.data['source'] as String,
        supersedesFxId: row.data['supersedes_fx_id'] as String?,
      );

  static void _checkBasis(String basis) {
    if (!_quoteBases.contains(basis)) {
      throw ArgumentError.value(basis, 'basis', 'Unknown quote basis');
    }
  }

  static void _checkSource(String source) {
    if (!_sources.contains(source)) {
      throw ArgumentError.value(source, 'source', 'Unknown source');
    }
  }

  static void _checkPositive(String text, String name) {
    final value = Decimal.tryParse(text);
    if (value == null || value <= Decimal.zero) {
      throw ArgumentError.value(text, name, 'Must be a decimal above zero');
    }
  }
}
