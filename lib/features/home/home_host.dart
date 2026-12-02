// X10 (SPEC 6.1; SCREENS X10): the Home route.
//
// Home always shows the summary (X10). A vault with no record shows the same
// screen with "-" tile values, and the Add chooser opens once so the person
// can add the first item (DECISIONS HOME-EMPTY).
library;

import 'package:flutter/widgets.dart';

import 'home_main_number.dart';
import 'home_models.dart';
import 'x10_home.dart';

/// Hosts the Home summary.
class HomeHost extends StatelessWidget {
  const HomeHost({
    required this.gateway,
    required this.onInbox,
    required this.onSettings,
    required this.onSpending,
    this.onCash,
    this.onCard,
    this.onInvestments,
    this.onSubscriptions,
    this.onFirstEmpty,
    this.onAvailable,
    this.onAbout,
    this.onSearch,
    this.onClose,
    this.mainNumber = defaultHomeMainNumber,
    super.key,
  });

  final HomeGateway gateway;
  final VoidCallback onInbox;
  final VoidCallback onSettings;
  final VoidCallback onSpending;

  /// Quick look tile targets.
  final VoidCallback? onCash;
  final ValueChanged<String?>? onCard;
  final VoidCallback? onInvestments;
  final VoidCallback? onSubscriptions;

  /// Home loaded with no record. Opens the Add chooser and reloads on return.
  final Future<void> Function()? onFirstEmpty;

  /// SPEC 4.4: the Home hero number.
  final HomeMainNumber mainNumber;

  /// X14: opens the available breakdown from the hero.
  final VoidCallback? onAvailable;

  /// X40b: opens About net worth from the hero.
  final VoidCallback? onAbout;

  /// X15: opens search.
  final VoidCallback? onSearch;

  /// Opens X70, the month close.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return X10Home(
      gateway: gateway,
      onInbox: onInbox,
      onSettings: onSettings,
      onSpending: onSpending,
      onCash: onCash,
      onCard: onCard,
      onInvestments: onInvestments,
      onSubscriptions: onSubscriptions,
      onFirstEmpty: onFirstEmpty,
      onAvailable: onAvailable,
      onAbout: onAbout,
      onSearch: onSearch,
      onClose: onClose,
      mainNumber: mainNumber,
    );
  }
}
