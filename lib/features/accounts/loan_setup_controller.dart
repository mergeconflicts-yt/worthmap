// X42b (SPEC 6.6, 9.2; SCREENS X47): the loan setup controller.
//
// The amount left is owed. The EMI, rate, rate type and EMI day make the
// repayment facts. The controller writes nothing until Save. Money uses Money
// and Decimal; no `double` (AGENTS 2.3, 6.4).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import 'account_models.dart';

/// The lifecycle of one X42b loan save.
enum LoanSetupStatus { editing, saving, saved, failed }

/// The loan draft and its save state.
final class LoanSetupController extends ChangeNotifier {
  LoanSetupController({
    required this.gateway,
    String currencyCode = 'USD',
  }) : _currencyCode = currencyCode;

  final LoanGateway gateway;

  String _name = '';
  String _currencyCode;
  String _amountLeftText = '';
  String _emiText = '';
  String _rateText = '';
  LoanRateType _rateType = LoanRateType.fixed;
  String _emiDayText = '';
  String _originalText = '';
  String _lender = '';
  LocalDate? _endDate;
  String? _payingAccountId;
  bool _includeInNetWorth = true;
  LoanSetupStatus _status = LoanSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get amountLeftText => _amountLeftText;
  String get emiText => _emiText;
  String get rateText => _rateText;
  LoanRateType get rateType => _rateType;
  String get emiDayText => _emiDayText;
  String get originalText => _originalText;
  String get lender => _lender;
  LocalDate? get endDate => _endDate;
  String? get payingAccountId => _payingAccountId;
  bool get includeInNetWorth => _includeInNetWorth;
  LoanSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  Money? get amountLeft => _parseAmount(_amountLeftText);
  Money? get emi => _parseAmount(_emiText);
  Money? get original => _parseAmount(_originalText);

  bool get amountLeftInvalid =>
      _amountLeftText.isNotEmpty &&
      _amountLeftText != '.' &&
      amountLeft == null;
  bool get emiInvalid => _emiText.trim().isNotEmpty && emi == null;
  bool get originalInvalid =>
      _originalText.trim().isNotEmpty && original == null;

  /// The rate in percent points (7 is 7%).
  Decimal? get ratePoints => _parseNumber(_rateText);

  /// The rate as a fraction of a whole (7% is 0.07).
  Decimal? get annualRate {
    final points = ratePoints;
    return points == null ? null : Percent.fromPoints(points).toFraction();
  }

  bool get rateInvalid {
    final points = ratePoints;
    return _rateText.trim().isNotEmpty &&
        (points == null || points < Decimal.zero);
  }

  /// SPEC 9.2: the EMI day is 1 to 31.
  bool get emiDayInvalid {
    final day = int.tryParse(_emiDayText.trim());
    return _emiDayText.trim().isNotEmpty &&
        (day == null || day < 1 || day > 31);
  }

  int? get emiDay => int.tryParse(_emiDayText.trim());

  /// SPEC 6.6: name, amount left, EMI, rate and rate type are required. The
  /// EMI day is required by the stored row. An entered zero is real.
  bool get canSave =>
      _status != LoanSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      amountLeft != null &&
      !amountLeftInvalid &&
      emi != null &&
      !emiInvalid &&
      annualRate != null &&
      !rateInvalid &&
      emiDay != null &&
      !emiDayInvalid &&
      !originalInvalid;

  void setName(String value) => _update(() => _name = value);
  void setCurrency(String code) => _update(() => _currencyCode = code);
  void setEmi(String value) => _update(() => _emiText = value);
  void setRate(String value) => _update(() => _rateText = value);
  void setRateType(LoanRateType value) => _update(() => _rateType = value);
  void setEmiDay(String value) => _update(() => _emiDayText = value);
  void setOriginal(String value) => _update(() => _originalText = value);
  void setLender(String value) => _update(() => _lender = value);
  void setEndDate(LocalDate? value) => _update(() => _endDate = value);
  void setPayingAccount(String? id) => _update(() => _payingAccountId = id);
  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// One keypad press on the amount left: a digit or the decimal point.
  void pressKey(String key) => _update(() {
        if (key == '.') {
          if (_amountLeftText.contains('.') || _currency.minorUnits == 0) {
            return;
          }
          _amountLeftText =
              _amountLeftText.isEmpty ? '0.' : '$_amountLeftText.';
          return;
        }
        if (!RegExp(r'^\d$').hasMatch(key)) {
          return;
        }
        if (_amountLeftText.contains('.') &&
            _digitsAfterPoint >= _currency.minorUnits) {
          return;
        }
        if (!_amountLeftText.contains('.') && _integerDigits >= 12) {
          return;
        }
        _amountLeftText = _amountLeftText == '0' ? key : '$_amountLeftText$key';
      });

  void deleteKey() => _update(() {
        if (_amountLeftText.isNotEmpty) {
          _amountLeftText =
              _amountLeftText.substring(0, _amountLeftText.length - 1);
        }
      });

  int get _digitsAfterPoint {
    final point = _amountLeftText.indexOf('.');
    return point < 0 ? 0 : _amountLeftText.length - point - 1;
  }

  int get _integerDigits {
    final point = _amountLeftText.indexOf('.');
    final whole =
        point < 0 ? _amountLeftText : _amountLeftText.substring(0, point);
    return whole.replaceFirst('-', '').length;
  }

  Money? _parseAmount(String text) {
    final decimal = _parseNumber(text);
    if (decimal == null) {
      return null;
    }
    try {
      return Money.fromDecimal(decimal, _currency);
    } on Object {
      return null;
    }
  }

  Decimal? _parseNumber(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == ',') {
      return null;
    }
    try {
      return Decimal.parse(trimmed.replaceAll(',', '.'));
    } on Object {
      return null;
    }
  }

  /// X42b: one `createLoan` command with the account, the anchor and the loan
  /// details. Returns the new account, or null on a failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = LoanSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = LoanSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      amountLeftMinor: amountLeft!.minor,
      emiMinor: emi!.minor,
      annualRate: annualRate!,
      rateType: _rateType,
      emiDay: emiDay!,
      originalMinor: original?.minor,
      lender: _lender.trim().isEmpty ? null : _lender.trim(),
      endDate: _endDate,
      payingAccountId: _payingAccountId,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = LoanSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createLoan(setup);
      _status = LoanSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = LoanSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = LoanSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  void _update(VoidCallback change) {
    if (_status == LoanSetupStatus.saved) {
      return;
    }
    change();
    if (_status == LoanSetupStatus.failed) {
      _status = LoanSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }
}
