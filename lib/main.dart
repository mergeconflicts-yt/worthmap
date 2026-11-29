import 'package:contour/app/app.dart';
import 'package:contour/app/demo/demo_bootstrap.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Keeps the debug semantics tree alive (see [main]).
SemanticsHandle? debugSemanticsHandle;

/// Entrypoint. A debug build starts the synthetic demo; a release build
/// starts the normal app with the factual unavailable gateways (PF-01).
///
/// A debug build keeps the semantics tree on, so a simulator review and the
/// UI automation driver can read every label. A release build leaves it to the
/// platform accessibility service.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kDebugMode) {
    debugSemanticsHandle = SemanticsBinding.instance.ensureSemantics();
  }
  runApp(kDebugMode ? const DemoBootstrap() : const ContourApp());
}
