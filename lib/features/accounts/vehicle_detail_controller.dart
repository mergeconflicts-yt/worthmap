// X41e (SPEC 6.6; SCREENS X41e; flow F10): the vehicle controller.
//
// It loads one vehicle, writes a real value and restarts the estimate.
library;

import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import 'account_detail_models.dart';
import 'account_models.dart';

/// The lifecycle of the X41e read.
enum VehicleDetailStatus { loading, ready, failed }

/// The X41e view and its write state.
final class VehicleDetailController extends ChangeNotifier {
  VehicleDetailController({
    required this.gateway,
    required this.accountId,
  });

  final AccountDetailGateway gateway;
  final String accountId;

  VehicleDetailView? _view;
  VehicleDetailStatus _status = VehicleDetailStatus.loading;
  AccountsErrorCode? _errorCode;
  bool _saving = false;

  VehicleDetailView? get view => _view;
  VehicleDetailStatus get status => _status;
  AccountsErrorCode? get errorCode => _errorCode;
  bool get saving => _saving;

  Future<void> load() async {
    _status = VehicleDetailStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      _view = await gateway.loadVehicle(accountId);
      _status = _view == null
          ? VehicleDetailStatus.failed
          : VehicleDetailStatus.ready;
      if (_view == null) {
        _errorCode = AccountsErrorCode.loadFailed;
      }
    } on AccountsError catch (error) {
      _errorCode = error.code;
      _status = VehicleDetailStatus.failed;
    } on Object {
      _errorCode = AccountsErrorCode.loadFailed;
      _status = VehicleDetailStatus.failed;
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
