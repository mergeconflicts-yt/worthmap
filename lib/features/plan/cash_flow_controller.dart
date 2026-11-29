// X50b (SPEC 4.8; SCREENS X50b; flow F14): the cash flow controller.
//
// It loads one paying account's forecast and writes nothing.
library;

import 'package:flutter/foundation.dart';

import 'cash_flow_models.dart';

/// The lifecycle of the X50b read.
enum CashFlowStatus { loading, ready, noAccount, failed }

/// The X50b view and its load state.
final class CashFlowController extends ChangeNotifier {
  CashFlowController({required this.gateway, this.accountId});

  final CashFlowGateway gateway;
  final String? accountId;

  CashFlowView? _view;
  CashFlowStatus _status = CashFlowStatus.loading;
  CashFlowErrorCode? _errorCode;

  CashFlowView? get view => _view;
  CashFlowStatus get status => _status;
  CashFlowErrorCode? get errorCode => _errorCode;

  Future<void> load() async {
    _status = CashFlowStatus.loading;
    _errorCode = null;
    notifyListeners();
    try {
      final view = await gateway.load(accountId: accountId);
      _view = view;
      if (view == null) {
        _status = CashFlowStatus.noAccount;
      } else {
        _status = CashFlowStatus.ready;
      }
    } on CashFlowError catch (error) {
      _errorCode = error.code;
      _status = CashFlowStatus.failed;
    } on Object {
      _errorCode = CashFlowErrorCode.loadFailed;
      _status = CashFlowStatus.failed;
    }
    notifyListeners();
  }
}
