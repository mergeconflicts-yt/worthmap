# Contour

Local-first personal finance app. No server, no account. No user data leaves
the device (AGENTS.md section 2). Phase 1 uses synthetic data only (PF-01).

## Setup

```
flutter pub get
```

`lib/design/tokens/tokens.g.dart` is committed (CR-01), so a clean clone builds
without running a generator.

## Commands

Run before every commit. All must pass (AGENTS.md section 4).

```
dart run tool/gen_tokens.dart          # regenerate tokens from tokens.json
flutter gen-l10n                       # strings (from T10)
dart format --set-exit-if-changed .
flutter analyze
dart run custom_lint                   # design and privacy lint rules (from T12)
dart run tool/check_tokens.dart
dart run tool/check_contrast.dart
flutter test
flutter test --tags golden
flutter test integration_test          # on a simulator or emulator
```

`dart run build_runner build -d` returns with the T06/T07 generators. It is not
a dependency until that task adds it (CR-08).

## Layout

See AGENTS.md section 3. Rules live in `AGENTS.md`, `spec.md` and `design.md`;
full detail is in `docs/`.

## Run the demo (debug only)

A debug build starts on Home with synthetic, in-memory data (PF-01: no
persistence).

```
flutter run
```

Home has a **Go to** card with Spending and Add a payment. The other screens
are in the demo menu at `/dev/gallery` (debug only), or open one directly:

```
flutter run --dart-define=DEMO_ROUTE=/x30
```

The seed writes through the normal command path, so the screens read real
repositories over a temporary SQLite database in memory. Nothing is saved to
disk and no key is used. The final Home is a Phase 4 screen; this build shows
the first-run Home with the demo entries.

A release build starts the normal app with the factual unavailable gateways;
the release composition still waits for DB-A, PF-01 and the tab shell.

## Run the real app in a simulator (debug only)

The real entry starts empty on the persistent dev vault. It is not the demo.

```
flutter run -t lib/main_real.dart
```

It opens Welcome on first run, then the first-run Home (X03). Saving the first
account switches Home to the full summary (X10) in the same session. The vault
uses `UnverifiedOpenCipher` until DB-A closes, so it is not encrypted and holds
simulator data only (`DEV-REAL-SIMULATOR-APP`). Delete the app to start again
from scratch.

