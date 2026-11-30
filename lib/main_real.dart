// DEV-REAL-SIMULATOR-APP entry point (PF-01). Debug builds only.
//
// Starts the real app from scratch: an empty persistent vault in the app
// container, no demo seed and no demo menu. A release build falls back to
// `main.dart`'s release path and never opens the unencrypted dev vault.
//
// Run: flutter run -t lib/main_real.dart
//
// DECISION-PENDING: PF-01, T07-CIPHER-BUILD.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/real/real_bootstrap.dart';

/// Keeps the debug semantics tree alive for the simulator review.
SemanticsHandle? debugSemanticsHandle;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode) {
    // No unencrypted vault on a release path (AGENTS 2.1).
    runApp(const ContourApp());
    return;
  }
  debugSemanticsHandle = SemanticsBinding.instance.ensureSemantics();
  runApp(const RealAppBootstrap());
}
