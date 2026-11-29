// X41f (SPEC 6.6; SCREENS X41f; flow F10): the term deposit controller.
//
// It loads one deposit, writes a real value and restarts the estimate.
library;

import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import 'account_detail_models.dart';
import 'account_models.dart';

/// The lifecycle of the X41f read.
enum DepositDetailStatus { loading, ready, failed }

/// The X41f view and its write state.
final class DepositDetailController extends ChangeNotifier {
  DepositDetailController({
    required this.gateway,
    required this.accountId,
  });

  final AccountDetailGateway gateway;
  final String accountId;

  DepositDetailView? _view;
  DepositDetailStatus _status = DepositDetailStatus.loading;
  AccountsErrorCode? _errorCode;
  bool _saving = false;

  DepositDetailView? get view => _view;
  DepositDetailStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;
  bool get saving => _saving;

  Future<void> load() async {
    _status = DepositDetailStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      _view = await gateway.loadDeposit(accountId);
      _status = _view == null
          ? DepositDetailStatus.failed
          : DepositDetailStatus.ready;
      if (_view == null) {
        _errorCode = AccountsErrorCode.loadFailed;
      }
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = DepositDetailStatus.failed;
    } on Object {
      _errorCode = AccountsErrorCode.loadFailed;
      _status = DepositDetailStatus.failed;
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
