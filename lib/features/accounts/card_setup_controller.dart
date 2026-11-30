// X42b (SPEC 6.6, 9.2; SCREENS X48): the credit card setup controller.
//
// The balance is the owed amount; the limit and the statement facts stay with
// the card. The controller writes nothing until Save. Money uses Money and
// Decimal; no `double` (AGENTS 2.3, 6.4).
library;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import 'account_models.dart';

/// The lifecycle of one X42b card save.
enum CardSetupStatus { editing, saving, saved, failed }

/// The card draft and its save state.
final class CardSetupController extends ChangeNotifier {
  CardSetupController({
    required this.gateway,
    String currencyCode = 'USD',
  }) : _currencyCode = currencyCode;

  final CardGateway gateway;

  String _name = '';
  String _currencyCode;
  String _balanceText = '';
  String _limitText = '';
  String _statementDayText = '';
  String _dueDayText = '';
  String? _payingAccountId;
  String _annualFeeText = '';
  LocalDate? _annualFeeDate;
  bool _includeInNetWorth = true;
  CardSetupStatus _status = CardSetupStatus.editing;
  AccountsErrorCode? _errorCode;

  String get name => _name;
  String get currencyCode => _currencyCode;
  String get balanceText => _balanceText;
  String get limitText => _limitText;
  String get statementDayText => _statementDayText;
  String get dueDayText => _dueDayText;
  String? get payingAccountId => _payingAccountId;
  String get annualFeeText => _annualFeeText;
  LocalDate? get annualFeeDate => _annualFeeDate;
  bool get includeInNetWorth => _includeInNetWorth;
  CardSetupStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;

  Currency get _currency => Currency.of(_currencyCode);

  Money? get balance => _parseAmount(_balanceText);
  Money? get creditLimit => _parseAmount(_limitText);
  Money? get annualFee {
    final fee = _parseAmount(_annualFeeText);
    if (fee == null || fee.isZero) {
      return null;
    }
    return fee;
  }

  bool get balanceInvalid =>
      _balanceText.isNotEmpty && _balanceText != '.' && balance == null;
  bool get limitInvalid => _limitText.trim().isNotEmpty && creditLimit == null;
  bool get feeInvalid =>
      _annualFeeText.trim().isNotEmpty && _parseAmount(_annualFeeText) == null;

  /// SPEC 9.2: the statement and due days are 1 to 31.
  bool get statementDayInvalid {
    final day = int.tryParse(_statementDayText.trim());
    return _statementDayText.trim().isNotEmpty &&
        (day == null || day < 1 || day > 31);
  }

  bool get dueDayInvalid {
    final day = int.tryParse(_dueDayText.trim());
    return _dueDayText.trim().isNotEmpty &&
        (day == null || day < 1 || day > 31);
  }

  int? get statementDay => int.tryParse(_statementDayText.trim());
  int? get dueDay => int.tryParse(_dueDayText.trim());

  /// The fee and its date go together (DATABASE_DESIGN 4.1). A zero fee is
  /// no fee.
  bool get feePairInvalid => (annualFee == null) != (_annualFeeDate == null);

  /// SPEC 6.6: name, limit, current balance and both days are required.
  bool get canSave =>
      _status != CardSetupStatus.saving &&
      _name.trim().isNotEmpty &&
      balance != null &&
      balance?.isNegative == false &&
      !balanceInvalid &&
      creditLimit != null &&
      !limitInvalid &&
      !feeInvalid &&
      statementDay != null &&
      dueDay != null &&
      !statementDayInvalid &&
      !dueDayInvalid &&
      !feePairInvalid;

  void setName(String value) => _update(() => _name = value);
  void setCurrency(String code) => _update(() => _currencyCode = code);
  void setLimit(String value) => _update(() => _limitText = value);
  void setStatementDay(String value) =>
      _update(() => _statementDayText = value);
  void setDueDay(String value) => _update(() => _dueDayText = value);
  void setPayingAccount(String? id) => _update(() => _payingAccountId = id);
  void setAnnualFee(String value) => _update(() => _annualFeeText = value);
  void setAnnualFeeDate(LocalDate? value) =>
      _update(() => _annualFeeDate = value);
  void setIncludeInNetWorth(bool value) =>
      _update(() => _includeInNetWorth = value);

  /// One keypad press on the balance: a digit or the decimal point.
  void pressKey(String key) => _update(() {
        if (key == '.') {
          if (_balanceText.contains('.') || _currency.minorUnits == 0) {
            return;
          }
          _balanceText = _balanceText.isEmpty ? '0.' : '$_balanceText.';
          return;
        }
        if (!RegExp(r'^\d$').hasMatch(key)) {
          return;
        }
        if (_balanceText.contains('.') &&
            _digitsAfterPoint >= _currency.minorUnits) {
          return;
        }
        if (!_balanceText.contains('.') && _integerDigits >= 12) {
          return;
        }
        _balanceText = _balanceText == '0' ? key : '$_balanceText$key';
      });

  void deleteKey() => _update(() {
        if (_balanceText.isNotEmpty) {
          _balanceText = _balanceText.substring(0, _balanceText.length - 1);
        }
      });

  int get _digitsAfterPoint {
    final point = _balanceText.indexOf('.');
    return point < 0 ? 0 : _balanceText.length - point - 1;
  }

  int get _integerDigits {
    final point = _balanceText.indexOf('.');
    final whole = point < 0 ? _balanceText : _balanceText.substring(0, point);
    return whole.replaceFirst('-', '').length;
  }

  Money? _parseAmount(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == ',') {
      return null;
    }
    try {
      return Money.fromDecimal(
        Decimal.parse(trimmed.replaceAll(',', '.')),
        _currency,
      );
    } on Object {
      return null;
    }
  }

  /// X42b: one `createCard` command with the account, the anchor and the card
  /// details. Returns the new account, or null on a failure.
  Future<AccountSummary?> save() async {
    if (!canSave) {
      _errorCode = AccountsErrorCode.invalidSetup;
      _status = CardSetupStatus.failed;
      notifyListeners();
      return null;
    }
    final setup = CardSetup(
      name: _name.trim(),
      currencyCode: _currencyCode,
      balanceMinor: balance!.minor,
      creditLimitMinor: creditLimit!.minor,
      statementDay: statementDay!,
      dueDay: dueDay!,
      payingAccountId: _payingAccountId,
      annualFeeMinor: annualFee?.minor,
      annualFeeDate: _annualFeeDate,
      includeInNetWorth: _includeInNetWorth,
    );
    _status = CardSetupStatus.saving;
    _errorCode = null;
    notifyListeners();
    try {
      final account = await gateway.createCard(setup);
      _status = CardSetupStatus.saved;
      notifyListeners();
      return account;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = CardSetupStatus.failed;
      notifyListeners();
      return null;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = CardSetupStatus.failed;
      notifyListeners();
      return null;
    }
  }

  void _update(VoidCallback change) {
    if (_status == CardSetupStatus.saved) {
      return;
    }
    change();
    if (_status == CardSetupStatus.failed) {
      _status = CardSetupStatus.editing;
      _errorCode = null;
    }
    notifyListeners();
  }
}
