// X42b (SPEC 6.6, 9.2; SCREENS X42bAddDeposit): the deposit setup controller.
//
// The controller holds the draft, validates it, previews the projection and
// calls the one gateway. It writes nothing until Save. The preview uses the
// P4-01 projection, so the form and the account detail show one number.
//
// Money uses Money and Decimal; no `double` (AGENTS 2.3, 6.4). No clock: the
// caller passes the local today (AGENTS 6.3).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../domain/values/value_projection.dart';
import 'account_models.dart';

/// The lifecycle of one X42b deposit save.
enum DepositSetupStatus { editing, saving, saved, failed }

/// The preview of one deposit under the entered rule (SPEC 4.9).
///
/// A null amount is unavailable; it shows Missing, never zero.
final class DepositPreview {
  const DepositPreview({
    required this.valueToday,
    required this.interestSoFar,
    required this.atMaturity,
  });

  /// The value on the read date, from the rule.
  final Money? valueToday;

  /// The growth since the start: value today less the amount put in.
  final Money? interestSoFar;

  /// The value on the maturity date.
  final Money? atMaturity;
}

/// The deposit draft and its save state. The widget listens and calls the
/// setters.
final class DepositSetupController extends ChangeNotifier {
  DepositSetupController({
    required this.gateway,
    required this.today,
    String currencyCode = 'USD',
  })  : _start = today,
        _currencyCode = currencyCode;

  final DepositGateway gateway;

  /// The local date for the default start and for the preview.
  final LocalDate today;

  String _name = '';
  String _currencyCode;
  String _amountText = '';
  String _rateText = '';
  Compounding _compounding = Compounding.monthly;
  LocalDate _start;
  LocalDate? _maturity;
  bool _renewsAutomatically = false;
  bool _includeInNetWorth = true;
  DepositSetupStatus _status = DepositSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get amountText => _amountText;
  String get rateText => _rateText;
  Compounding get compounding => _compounding;
  LocalDate get start => _start;
  LocalDate? get maturity => _maturity;
  bool get renewsAutomatically => _renewsAutomatically;
  bool get includeInNetWorth => _includeInNetWorth;
  DepositSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  /// The entered amount, or null while the field is empty ("Missing").
  Money? get principal => _parseAmount(_amountText);

  /// A non-empty amount that cannot be read is invalid, not Missing.
  bool get amountInvalid =>
      _amountText.isNotEmpty && _amountText != '.' && principal == null;

  /// The rate in percent points (4.1 is 4.1%), or null while empty.
  Decimal? get ratePoints {
    final text = _rateText.trim();
    if (text.isEmpty || text == '.' || text == ',') {
      return null;
    }
    try {
      return Decimal.parse(text.replaceAll(',', '.'));
    } on Object {
      return null;
    }
  }

  /// The rate as a fraction of a whole (4.1% is 0.041).
  Decimal? get annualRate {
    final points = ratePoints;
    return points == null ? null : Percent.fromPoints(points).toFraction();
  }

  /// A non-empty rate that is not a number, or is negative.
  bool get rateInvalid {
    final points = ratePoints;
    return _rateText.trim().isNotEmpty &&
        (points == null || points < Decimal.zero);
  }

  /// A maturity on or before the start is invalid. Save stays blocked.
  bool get maturityInvalid {
    final value = _maturity;
    return value != null && value.compareTo(_start) <= 0;
  }

  /// SPEC 6.6: amount, rate, start and maturity are required. An entered zero
  /// is a real amount (G01-E).
  bool get canSave =>
      _status != DepositSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      principal != null &&
      !amountInvalid &&
      annualRate != null &&
      !rateInvalid &&
      _maturity != null &&
      !maturityInvalid;

  /// The projection for the entered rule. Unavailable parts are null.
  DepositPreview get preview {
    final amount = principal;
    final rate = annualRate;
    final end = _maturity;
    if (amount == null || amountInvalid || rate == null || rateInvalid) {
      return const DepositPreview(
        valueToday: null,
        interestSoFar: null,
        atMaturity: null,
      );
    }
    final valueToday = _amountOf(
      projectInterest(
        principal: amount,
        annualRate: rate,
        compounding: _compounding,
        start: _start,
        asOf: today,
        maturity: end,
      ),
    );
    final atMaturity = end == null || maturityInvalid
        ? null
        : _amountOf(
            projectInterest(
              principal: amount,
              annualRate: rate,
              compounding: _compounding,
              start: _start,
              asOf: end,
              maturity: end,
            ),
          );
    return DepositPreview(
      valueToday: valueToday,
      interestSoFar: valueToday == null ? null : valueToday - amount,
      atMaturity: atMaturity,
    );
  }

  void setName(String value) => _update(() => _name = value);

  void setCurrency(String code) => _update(() => _currencyCode = code);

  void setRate(String value) => _update(() => _rateText = value);

  void setCompounding(Compounding value) => _update(() => _compounding = value);

  void setStart(LocalDate value) => _update(() => _start = value);

  void setMaturity(LocalDate value) => _update(() => _maturity = value);

  void setRenewsAutomatically(bool value) =>
      _update(() => _renewsAutomatically = value);

  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// One keypad press: a digit or the decimal point.
  void pressKey(String key) => _update(() {
        if (key == '.') {
          if (_amountText.contains('.') || _currency.minorUnits == 0) {
            return;
          }
          _amountText = _amountText.isEmpty ? '0.' : '$_amountText.';
          return;
        }
        if (!RegExp(r'^\d$').hasMatch(key)) {
          return;
        }
        if (_amountText.contains('.') &&
            _digitsAfterPoint >= _currency.minorUnits) {
          return;
        }
        if (!_amountText.contains('.') && _integerDigits >= 12) {
          return;
        }
        _amountText = _amountText == '0' ? key : '$_amountText$key';
      });

  void deleteKey() => _update(() {
        if (_amountText.isNotEmpty) {
          _amountText = _amountText.substring(0, _amountText.length - 1);
        }
      });

  int get _digitsAfterPoint {
    final point = _amountText.indexOf('.');
    return point < 0 ? 0 : _amountText.length - point - 1;
  }

  int get _integerDigits {
    final point = _amountText.indexOf('.');
    final whole = point < 0 ? _amountText : _amountText.substring(0, point);
    return whole.replaceFirst('-', '').length;
  }

  Money? _parseAmount(String text) {
    if (text.isEmpty || text == '.') {
      return null;
    }
    try {
      return Money.fromDecimal(Decimal.parse(text), _currency);
    } on Object {
      return null;
    }
  }

  /// X42b: one `createDeposit` command with the account, the anchor and the
  /// interest rule. Returns the new account, or null on a failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = DepositSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = DepositSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      amountMinor: principal!.minor,
      annualRate: annualRate!,
      compounding: _compounding,
      start: _start,
      maturity: _maturity!,
      renewsAutomatically: _renewsAutomatically,
      countsAsCash: false,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = DepositSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createDeposit(setup);
      _status = DepositSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = DepositSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = DepositSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  void _update(VoidCallback change) {
    if (_status == DepositSetupStatus.saved) {
      return;
    }
    change();
    if (_status == DepositSetupStatus.failed) {
      _status = DepositSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }

  static Money? _amountOf(ProjectedValue value) => switch (value) {
        KnownValue(:final amount) => amount,
        EstimatedValue(:final amount) => amount,
        UnavailableValue() => null,
      };
}
