# Contour — interrupted restore test (F20-E)

Status: **iOS simulator run passed on 2026-12-11.** This file is the test
plan and the result sheet. Phase 4 keeps the F20-E item partly open: Android
and the process-kill run are not done.

Sources: SPEC 14, SPEC 17.1 Phase 4; flows F20-E; DECISIONS `CLOSED-G11`
(one complete generation), `X83-RESTORE`, `RESTORE-FAULT-SEAM`;
`docs/TASKS_PHASE4.md` P4-22.

## What the test proves

- A restore that stops at a durable switch step never leaves a partial
  generation at the active path. At the two steps after the pointer switch
  the new file is complete but its post-switch check did not run.
- After the next start, exactly one complete generation opens: the old one
  before the pointer switch, the new one after it.
- The switch journal is removed at every stop point (`reconcileInterruptedRestore`).
- The plaintext staged copy of the snapshot is removed at the next start.
- A previous file that survives the interruption is complete, never a
  partial copy.

`CLOSED-G11` says a rename alone is not evidence. The matrix runs in the
iOS simulator engine, so the proof is fault injection at the Dart switch;
the process-kill evidence on a device stays open.

## Fault matrix

`SnapshotRestorer.onSwitchStep` is the test seam. It is null on every
release path (`DECISIONS RESTORE-FAULT-SEAM`). A test throws
`RestoreInterruption(step)`, and the switch stops without a rollback. The
journal and the files stay as a process kill would leave them.

Steps run in this order in `apply`:

| Stop point | Files left | Selected generation | Accounts |
|---|---|---|---|
| `journalWritten` | active, journal, staged | old | 2 |
| `previousDeleted` | active, journal, staged | old | 2 |
| `activeRenamed` | previous, journal, staged (no active) | old | 2 |
| `sidecarsDeleted` | previous, journal, staged (no active) | old | 2 |
| `stagedRenamed` | active (new), previous, journal | new | 1 |
| `verified` | active (new), previous, journal | new | 1 |

The staged copy is a plaintext database in `recovery/restore`. The next
start deletes it (`reconcileInterruptedRestore`); the test asserts that the
folder is empty. It is app-private and PF-01 already governs the active file.

The fixture: the active database holds two accounts, the snapshot holds one
account. The count names the selected generation, so a test cannot pass by
opening a fresh empty vault.

## How to run

iOS simulator (the simulator named in `flutter devices`):

```
flutter test integration_test/phase4_restore_fault_test.dart -d <simulator-id>
```

Android emulator (when an SDK is on the host):

```
flutter test integration_test/phase4_restore_fault_test.dart -d <emulator-id>
```

The test uses the app sandbox only. The data is synthetic. No file leaves
the device, and no amount, account name or vault path is printed. Drift
prints its multiple-database debug warning with a stack trace; it holds no
user data.

## Result sheet

| Date | Platform | Build | Cases | Result | Notes |
|---|---|---|---|---|---|
| 2026-12-11 | iOS simulator, iPhone 18 Pro (iOS 27.0) | `main` | 6 | pass | 6 of 6 steps. The full suite runs 8 tests in 3 files in 1:42. |
| — | Android emulator | — | 6 | not run | No Android SDK on this host. |

Record one row per run. A failed case names only the step.

## Limits

- A fault injection stops the Dart switch, not the OS process. It proves the
  journal and file rules at every durable step. The process-kill run needs a
  physical device and stays in the F20-E gate until it passes.
- At `stagedRenamed` the new file is complete and validated during `prepare`,
  but the post-switch check did not run. `reconcileInterruptedRestore` does
  not read a file, so it cannot check it. The active-pointer format stays
  open (`X83-RESTORE-POINTER`).
- PF-01 stays open. This test does not prove phone confinement and makes no
  release-readiness claim.
- No Android run is possible on this host. The Android half of F20-E stays
  open.
