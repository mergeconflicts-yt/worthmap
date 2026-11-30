// X42b (SPEC 6.6, 9.2; SCREENS X41e): the vehicle setup controller.
//
// The value today first, then the name and the depreciation rate that make the
// estimate. The controller writes nothing until Save. Money uses Money and
// Decimal; no `double` (AGENTS 2.3, 6.4).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import 'account_models.dart';

/// The lifecycle of one X42b vehicle save.
enum VehicleSetupStatus { editing, saving, saved, failed }

/// The vehicle draft and its save state.
final class VehicleSetupController extends ChangeNotifier {
  VehicleSetupController({
    required this.gateway,
    String currencyCode = 'USD',
  }) : _currencyCode = currencyCode;

  final VehicleGateway gateway;

  String _name = '';
  String _currencyCode;
  String _valueText = '';
  String _rateText = '';
  bool _includeInNetWorth = true;
  VehicleSetupStatus _status = VehicleSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get valueText => _valueText;
  String get rateText => _rateText;
  bool get includeInNetWorth => _includeInNetWorth;
  VehicleSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  /// The entered value, or null while the field is empty ("Missing").
  Money? get value => _parseAmount(_valueText);

  /// A non-empty value that cannot be read is invalid, not Missing.
  bool get valueInvalid =>
      _valueText.isNotEmpty && _valueText != '.' && value == null;

  /// The rate in percent points (10 is 10% a year), or null while empty.
  Decimal? get depreciationPoints => _parseNumber(_rateText);

  /// The rate as a fraction of a whole (10% is 0.10).
  Decimal? get annualDepreciationRate {
    final points = depreciationPoints;
    return points == null ? null : Percent.fromPoints(points).toFraction();
  }

  /// A non-empty rate that is not a number, or is negative.
  bool get rateInvalid {
    final points = depreciationPoints;
    return _rateText.trim().isNotEmpty &&
        (points == null || points < Decimal.zero);
  }

  /// SPEC 6.6: a name and a value today are required. The rate is optional.
  /// An entered zero value is real (G01-E).
  bool get canSave =>
      _status != VehicleSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      value != null &&
      !valueInvalid &&
      !rateInvalid;

  void setName(String value) => _update(() => _name = value);

  void setCurrency(String code) => _update(() => _currencyCode = code);

  void setRate(String value) => _update(() => _rateText = value);

  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// One keypad press on the value: a digit or the decimal point.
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

  /// X42b: one `createVehicle` command with the account, the valuation anchor
  /// and the depreciation rule. Returns the new account, or null on a failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = VehicleSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = VehicleSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      valueMinor: value!.minor,
      annualDepreciationRate: annualDepreciationRate,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = VehicleSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createVehicle(setup);
      _status = VehicleSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = VehicleSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = VehicleSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  void _update(VoidCallback change) {
    if (_status == VehicleSetupStatus.saved) {
      return;
    }
    change();
    if (_status == VehicleSetupStatus.failed) {
      _status = VehicleSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }
}
