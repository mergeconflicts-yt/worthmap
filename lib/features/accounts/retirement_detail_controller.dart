// X41c (SPEC 6.6; SCREENS X41c; flow F10): the retirement detail controller.
//
// It loads one pension, writes a real value and offers the estimate. Nothing
// is written before Save.
library;

import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import 'account_detail_models.dart';
import 'account_models.dart';

/// The lifecycle of the X41c read.
enum RetirementDetailStatus { loading, ready, failed }

/// The X41c view and its write state.
final class RetirementDetailController extends ChangeNotifier {
  RetirementDetailController({
    required this.gateway,
    required this.accountId,
  });

  final AccountDetailGateway gateway;
  final String accountId;

  RetirementDetailView? _view;
  RetirementDetailStatus _status = RetirementDetailStatus.loading;
  AccountsErrorCode? _errorCode;
  bool _saving = false;

  RetirementDetailView? get view => _view;
  RetirementDetailStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;
  bool get saving => _saving;

  Future<void> load() async {
    _status = RetirementDetailStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      _view = await gateway.loadRetirement(accountId);
      _status = _view == null
          ? RetirementDetailStatus.failed
          : RetirementDetailStatus.ready;
      if (_view == null) {
        _errorCode = AccountsErrorCode.loadFailed;
      }
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = RetirementDetailStatus.failed;
    } on Object {
      _errorCode = AccountsErrorCode.loadFailed;
      _status = RetirementDetailStatus.failed;
    }
    notifyListeners();
  }

  Future<bool> setValue({
    required int valueMinor,
    required LocalDate date,
  }) async {
    if (_saving) {
      return false;
    }
    _saving = true;
    notifyListeners();
    try {
      await gateway.setValue(
        accountId: accountId,
        valueMinor: valueMinor,
        date: date,
      );
      await load();
      return true;
    } on AccountsError catch (error) {
      _errorCode = error.code;
      notifyListeners();
      return false;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      notifyListeners();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
