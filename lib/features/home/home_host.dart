// X03/X10 (SPEC 6.1; SCREENS X03, X10): the Home route.
//
// The first-run Home (X03) shows until the first account exists. Saving the
// first account refreshes this route, so Home becomes the normal summary
// (X10) without a restart. The gateway load is the same read X10 uses.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';
import 'home_models.dart';
import 'x03_home_first.dart';
import 'x10_home.dart';

/// Chooses X03 or X10 from the account count.
class HomeHost extends StatefulWidget {
  const HomeHost({
    required this.gateway,
    required this.onInbox,
    required this.onSettings,
    required this.onSpending,
    required this.onAddAccount,
    this.onCash,
    this.onCard,
    this.onInvestments,
    this.onSubscriptions,
    this.currencyCode = 'USD',
    super.key,
  });

  final HomeGateway gateway;
  final VoidCallback onInbox;
  final VoidCallback onSettings;
  final VoidCallback onSpending;

  /// Opens account setup. Returns true when an account was saved, so this
  /// route can reload and switch to X10.
  final Future<bool> Function() onAddAccount;

  /// Quick look tile targets.
  final VoidCallback? onCash;
  final ValueChanged<String?>? onCard;
  final VoidCallback? onInvestments;
  final VoidCallback? onSubscriptions;

  /// The main currency for the X03 date line.
  final String currencyCode;

  @override
  State<HomeHost> createState() => _HomeHostState();
}

class _HomeHostState extends State<HomeHost> {
  HomeSummary? _summary;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final summary = await widget.gateway.load();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _failed = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _addAccount() async {
    final saved = await widget.onAddAccount();
    if (!saved || !mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final summary = _summary;
    if (summary == null) {
      if (_failed) {
        return X03HomeFirstRun(
          onAddAccount: () => unawaited(_addAccount()),
          currencyCode: widget.currencyCode,
        );
      }
      return PageBackground(
        child: Center(
          child: Text(
            l.spendingLoading,
            style: AppText.body.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ),
      );
    }
    if (summary.accountCount == 0) {
      return X03HomeFirstRun(
        onAddAccount: () => unawaited(_addAccount()),
        currencyCode: widget.currencyCode,
      );
    }
    return X10Home(
      gateway: widget.gateway,
      onInbox: widget.onInbox,
      onSettings: widget.onSettings,
      onSpending: widget.onSpending,
      onCash: widget.onCash,
      onCard: widget.onCard,
      onInvestments: widget.onInvestments,
      onSubscriptions: widget.onSubscriptions,
    );
  }
}
