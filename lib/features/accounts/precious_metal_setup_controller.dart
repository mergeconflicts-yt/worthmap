// X42b (SPEC 6.6, 9.2; SCREENS X42b): the gold and silver setup controller.
//
// Weight, unit and purity make the value with the price per unit. The price
// is optional: without one the value is Missing, never zero. The controller
// writes nothing until Save (SPEC 8.16). Money uses Money and Decimal; no
// `double` (AGENTS 2.3, 6.4).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/values/value_projection.dart';
import 'account_models.dart';

/// The lifecycle of one gold and silver save.
enum PreciousMetalSetupStatus { editing, saving, saved, failed }

/// The gold and silver draft and its save state.
final class PreciousMetalSetupController extends ChangeNotifier {
  PreciousMetalSetupController({
    required this.gateway,
    required this.today,
    String currencyCode = 'USD',
  }) : _currencyCode = currencyCode;

  final PreciousMetalGateway gateway;
  final LocalDate today;

  String _name = '';
  String _currencyCode;
  String _weightText = '';
  String _purityText = '';
  String _priceText = '';
  WeightUnit _unit = WeightUnit.gram;
  bool _includeInNetWorth = true;
  PreciousMetalSetupStatus _status = PreciousMetalSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get weightText => _weightText;
  String get purityText => _purityText;
  String get priceText => _priceText;
  WeightUnit get unit => _unit;
  bool get includeInNetWorth => _includeInNetWorth;
  PreciousMetalSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  /// The entered weight, or null while empty.
  Decimal? get weight => _parseDecimal(_weightText);

  /// A non-empty weight that is not above zero is invalid, not Missing.
  bool get weightInvalid {
    final value = weight;
    return _weightText.trim().isNotEmpty &&
        (value == null || value <= Decimal.zero);
  }

  /// The entered purity as a fraction of pure metal.
  Decimal? get purity => _parseDecimal(_purityText);

  /// A purity outside (0, 1] is invalid.
  bool get purityInvalid {
    final value = purity;
    return _purityText.trim().isNotEmpty &&
        (value == null || value <= Decimal.zero || value > Decimal.one);
  }

  /// The price of one unit, or null when empty.
  Money? get pricePerUnit {
    final parsed = _parseDecimal(_priceText);
    if (parsed == null) {
      return null;
    }
    try {
      return Money.fromDecimal(parsed, _currency);
    } on Object {
      return null;
    }
  }

  /// A non-empty price that cannot be read or is negative is invalid.
  bool get priceInvalid {
    if (_priceText.trim().isEmpty) {
      return false;
    }
    final parsed = _parseDecimal(_priceText);
    final money = pricePerUnit;
    return parsed == null || parsed <= Decimal.zero || money == null;
  }

  /// SPEC 9.2: weight x purity x the price per unit at the local today.
  /// Null when a required input is absent or no price is recorded.
  Money? get valueToday {
    final w = weight;
    final p = purity;
    if (w == null || p == null || weightInvalid || purityInvalid) {
      return null;
    }
    final projected = projectWeightAndPrice(
      weight: w,
      purity: p,
      pricePerUnit: pricePerUnit,
      asOf: today,
    );
    return projected is EstimatedValue ? projected.amount : null;
  }

  /// SPEC 6.6: a name, a weight and a purity are required. The price is
  /// optional, and a missing price leaves the value Missing.
  bool get canSave =>
      _status != PreciousMetalSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      weight != null &&
      !weightInvalid &&
      purity != null &&
      !purityInvalid &&
      !priceInvalid;

  void setName(String value) => _update(() => _name = value);

  void setCurrency(String code) => _update(() => _currencyCode = code);

  void setWeight(String value) => _update(() => _weightText = value);

  void setPurity(String value) => _update(() => _purityText = value);

  void setPrice(String value) => _update(() => _priceText = value);

  void setUnit(WeightUnit value) => _update(() => _unit = value);

  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// X42b: one command with the account, the optional anchor and the
  /// weight-and-price rule. Returns the new account, or null on a failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = PreciousMetalSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = PreciousMetalSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      weight: weight!,
      unit: _unit,
      purity: purity!,
      pricePerUnitMinor: priceInvalid ? null : pricePerUnit?.minor,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = PreciousMetalSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createPreciousMetal(setup);
      _status = PreciousMetalSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = PreciousMetalSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = PreciousMetalSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  Decimal? _parseDecimal(String text) {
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

  void _update(VoidCallback change) {
    if (_status == PreciousMetalSetupStatus.saved) {
      return;
    }
    change();
    if (_status == PreciousMetalSetupStatus.failed) {
      _status = PreciousMetalSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }
}
