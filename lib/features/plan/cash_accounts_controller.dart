// X41d (SPEC 4.4; SCREENS X41d; flow F10): the cash and bank controller.
//
// It loads every cash account with its forecast and writes nothing.
library;

import 'package:flutter/foundation.dart';

import 'cash_flow_models.dart';

/// The lifecycle of the X41d read.
enum CashAccountsStatus { loading, ready, noAccount, failed }

/// The X41d view and its load state.
final class CashAccountsController extends ChangeNotifier {
  CashAccountsController({required this.gateway});

  final CashFlowGateway gateway;

  CashAccountsView? _view;
  CashAccountsStatus _status = CashAccountsStatus.loading;
  CashFlowErrorCode? _errorCode;

  CashAccountsView? get view => _view;
  CashAccountsStatus get status => _status;
  CashFlowErrorCode? get errorCode => _errorCode;

  Future<void> load() async {
    _status = CashAccountsStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      final view = await gateway.loadAll();
      _view = view;
      _status = view == null
          ? CashAccountsStatus.noAccount
          : CashAccountsStatus.ready;
    } on CashFlowError catch (error) {
      _errorCode = error.code;
      _status = CashAccountsStatus.failed;
    } on Object {
      _errorCode = CashFlowErrorCode.loadFailed;
      _status = CashAccountsStatus.failed;
    }
    notifyListeners();
  }
}
