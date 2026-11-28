// X41 (SPEC 6.6; flow F10): the account detail controller.
//
// It loads one account, saves a real value and changes the two switches. A
// failed write keeps the loaded view; nothing is written before Save.
library;

import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import 'account_detail_models.dart';
import 'account_models.dart';

/// The lifecycle of the X41 read.
enum AccountDetailStatus { loading, ready, failed }

/// The X41 view and its write state.
final class AccountDetailController extends ChangeNotifier {
  AccountDetailController({
    required this.gateway,
    required this.accountId,
    required this.today,
  });

  final AccountDetailGateway gateway;
  final String accountId;
  final LocalDate today;

  AccountDetailView? _view;
  AccountDetailStatus _status = AccountDetailStatus.loading;
  AccountsErrorCode? _errorCode;
  bool _saving = false;

  AccountDetailView? get view => _view;
  AccountDetailStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;
  bool get saving => _saving;

  Future<void> load() async {
    _status = AccountDetailStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      _view = await gateway.load(accountId);
      _status = _view == null
          ? AccountDetailStatus.failed
          : AccountDetailStatus.ready;
      if (_view == null) {
        _errorCode = AccountsErrorCode.loadFailed;
      }
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = AccountDetailStatus.failed;
    } on Object {
      _errorCode = AccountsErrorCode.loadFailed;
      _status = AccountDetailStatus.failed;
    }
    notifyListeners();
  }

  /// X41b: records a real value and date, then reloads the view.
  Future<bool> setValue({
    required int valueMinor,
    required LocalDate date,
  }) async {
    if (_saving) {
      return false;
    }
    _saving = true;
    _errorCode = null;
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
      _status = AccountDetailStatus.failed;
      notifyListeners();
      return false;
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      _status = AccountDetailStatus.failed;
      notifyListeners();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> setCountsAsCash(bool value) => _writeFlags(
        countsAsCash: value,
        includeInNetWorth: _view?.includeInNetWorth ?? true,
      );

  Future<void> setIncludeInNetWorth(bool value) => _writeFlags(
        countsAsCash: _view?.countsAsCash ?? false,
        includeInNetWorth: value,
      );

  Future<void> _writeFlags({
    required bool countsAsCash,
    required bool includeInNetWorth,
  }) async {
    if (_saving) {
      return;
    }
    _saving = true;
    notifyListeners();
    try {
      if (countsAsCash != (_view?.countsAsCash ?? false)) {
        await gateway.setCountsAsCash(accountId, countsAsCash);
      }
      if (includeInNetWorth != (_view?.includeInNetWorth ?? true)) {
        await gateway.setIncludeInNetWorth(accountId, includeInNetWorth);
      }
      await load();
    } on AccountsError catch (error) {
      _errorCode = error.code;
      notifyListeners();
    } on Object {
      _errorCode = AccountsErrorCode.saveFailed;
      notifyListeners();
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
