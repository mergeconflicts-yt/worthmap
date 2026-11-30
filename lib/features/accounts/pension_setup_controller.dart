// X42b (SPEC 6.6, 9.2; SCREENS X42c retirement types): the pension setup
// controller.
//
// The statement value is the last real value; the optional contribution and
// rate make the rule that estimates later. The controller writes nothing
// until Save. Money uses Money and Decimal; no `double` (AGENTS 2.3, 6.4).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import 'account_models.dart';

/// The lifecycle of one X42b pension save.
enum PensionSetupStatus { editing, saving, saved, failed }

/// The pension draft and its save state. The widget listens and calls the
/// setters.
final class PensionSetupController extends ChangeNotifier {
  PensionSetupController({
    required this.gateway,
    required this.today,
    String currencyCode = 'USD',
  })  : _statementDate = today,
        _currencyCode = currencyCode;

  final PensionGateway gateway;

  /// The local date for the default statement date.
  final LocalDate today;

  String _name = '';
  String _currencyCode;
  String _valueText = '';
  String _contributionText = '';
  String _employerText = '';
  String _rateText = '';
  LocalDate _statementDate;
  bool _includeInNetWorth = true;
  PensionSetupStatus _status = PensionSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get valueText => _valueText;
  String get contributionText => _contributionText;
  String get employerText => _employerText;
  String get rateText => _rateText;
  LocalDate get statementDate => _statementDate;
  bool get includeInNetWorth => _includeInNetWorth;
  PensionSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  /// The statement value, or null while the field is empty ("Missing").
  Money? get value => _parseAmount(_valueText);

  bool get valueInvalid =>
      _valueText.isNotEmpty && _valueText != '.' && value == null;

  /// The monthly contribution. Empty means the user entered none.
  Money? get contribution => _parseOptionalAmount(_contributionText);

  /// The employer part. Empty means the user entered none.
  Money? get employerContribution => _parseOptionalAmount(_employerText);

  bool get contributionInvalid =>
      _contributionText.trim().isNotEmpty && contribution == null;

  bool get employerInvalid =>
      _employerText.trim().isNotEmpty && employerContribution == null;

  /// The rate in percent points (5 is 5%), or null while empty.
  Decimal? get ratePoints => _parseNumber(_rateText);

  /// The rate as a fraction of a whole (5% is 0.05).
  Decimal? get annualRate {
    final points = ratePoints;
    return points == null ? null : Percent.fromPoints(points).toFraction();
  }

  bool get rateInvalid {
    final points = ratePoints;
    return _rateText.trim().isNotEmpty &&
        (points == null || points < Decimal.zero);
  }

  /// A contribution without a rate cannot grow; the user enters the rate, or
  /// the form saves the statement value only.
  bool get contributionWithoutRate {
    final hasContribution = (contribution?.minor ?? 0) > 0 ||
        (employerContribution?.minor ?? 0) > 0;
    return hasContribution && annualRate == null;
  }

  /// SPEC 6.6: name and value today are required. An entered zero is real.
  bool get canSave =>
      _status != PensionSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      value != null &&
      !valueInvalid &&
      !contributionInvalid &&
      !employerInvalid &&
      !rateInvalid &&
      !contributionWithoutRate;

  void setName(String value) => _update(() => _name = value);

  void setCurrency(String code) => _update(() => _currencyCode = code);

  void setContribution(String value) =>
      _update(() => _contributionText = value);

  void setEmployerContribution(String value) =>
      _update(() => _employerText = value);

  void setRate(String value) => _update(() => _rateText = value);

  void setStatementDate(LocalDate value) =>
      _update(() => _statementDate = value);

  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// One keypad press: a digit or the decimal point.
  void pressKey(String key) => _update(() {
        if (key == '.') {
          if (_valueText.contains('.') || _currency.minorUnits == 0) {
            return;
          }
          _valueText = _valueText.isEmpty ? '0.' : '$_valueText.';
          return;
        }
        if (!RegExp(r'^\d$').hasMatch(key)) {
          return;
        }
        if (_valueText.contains('.') &&
            _digitsAfterPoint >= _currency.minorUnits) {
          return;
        }
        if (!_valueText.contains('.') && _integerDigits >= 12) {
          return;
        }
        _valueText = _valueText == '0' ? key : '$_valueText$key';
      });

  void deleteKey() => _update(() {
        if (_valueText.isNotEmpty) {
          _valueText = _valueText.substring(0, _valueText.length - 1);
        }
      });

  int get _digitsAfterPoint {
    final point = _valueText.indexOf('.');
    return point < 0 ? 0 : _valueText.length - point - 1;
  }

  int get _integerDigits {
    final point = _valueText.indexOf('.');
    final whole = point < 0 ? _valueText : _valueText.substring(0, point);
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

  Money? _parseOptionalAmount(String text) =>
      text.trim().isEmpty ? null : _parseAmount(text.trim());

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

  /// X42b: one `createPension` command with the account, the statement anchor
  /// and the contribution rule. Returns the new account, or null on failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = PensionSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = PensionSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      valueMinor: value!.minor,
      statementDate: _statementDate,
      contributionMinor: contribution?.minor,
      employerContributionMinor: employerContribution?.minor,
      annualRate: annualRate,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = PensionSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createPension(setup);
      _status = PensionSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = PensionSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = PensionSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  void _update(VoidCallback change) {
    if (_status == PensionSetupStatus.saved) {
      return;
    }
    change();
    if (_status == PensionSetupStatus.failed) {
      _status = PensionSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }
}
