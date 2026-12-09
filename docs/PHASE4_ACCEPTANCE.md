# Contour — Phase 4 acceptance (position slice, 2026-12-09)

Scope: SPEC 17.1 Phase 4. Evidence was produced on this host (macOS, Flutter
test VM) from `main` after the P4-22 recovery and P4-03 gold and silver merges
on 2026-12-09. No device or simulator run is claimed.

## Commands

| Command | Result |
|---|---|
| `dart run tool/gen_tokens.dart` | pass, no diff |
| `dart run build_runner build -d` | not available: not a dependency in this checkout |
| `flutter gen-l10n` | pass |
| `dart format --set-exit-if-changed .` | pass, 0 changed |
| `flutter analyze` | pass, no issues |
| `dart run custom_lint` | pass, no issues |
| `dart run tool/check_tokens.dart` | OK |
| `dart run tool/check_contrast.dart` | OK, 545 pairs |
| `flutter test` | pass, 2101 tests |
| `flutter test --tags golden` | pass, 389 goldens |
| `flutter test integration_test` | not run: no simulator on this host |

## SPEC 17.1 "Accept when"

| Item | State | Evidence |
|---|---|---|
| Users understand Home in 3–5 seconds | **not met** | No user test was run. X10, X11, X13 and X14 have widget tests and goldens; no timing or comprehension result exists. |
| Every section 4 number matches the Appendix A fixture | **partly met** | `test/fixtures/appendix_a.dart`; `test/domain/values/value_projection_test.dart`; `test/domain/numbers/` (available, bridge, spending, wealth change); `test/features/plan/x41d_cash_bank_test.dart`; `test/features/wealth/x46_owe_gateway_test.dart`; `test/features/plan/cash_flow_gateway_test.dart`. Several screens use prepared views, so not every screen reads the fixture end to end. |
| A recorded buy, sell and dividend match the Appendix A cost basis, realised gain and dividend totals | **met** | `test/domain/investments/event_draft_test.dart`, `sale_ledger_test.dart`, `dividends_test.dart`, `invested_test.dart`; `test/data/investments_test.dart`; `test/features/investments/c04_event_test.dart` and `c04_gateway_test.dart`. |
| Attribution adds up | **met** | `test/domain/numbers/net_worth_bridge_test.dart` and `net_worth_parts_test.dart` (the four parts add up; a missing part is Missing, never a residual). |
| Interest and contribution projections match fixtures | **met** | `test/domain/values/value_projection_test.dart` (interest, contribution, weight and price, depreciation; 26 tests). |
| TWR and XIRR fixtures pass (13.12) | **met** | `test/domain/returns/returns_test.dart`, `xirr_test.dart` and `decimal_math_test.dart`; `test/features/investments/x43g_returns_test.dart`. |
| A local snapshot restores with identical totals | **met** | `test/data/restore_totals_test.dart` writes the eight Appendix A position accounts, reads You own $197,462.26, You owe $9,640.00 and net worth $187,822.26, snapshots, adds an account, restores, and reads the same three totals. `test/data/restore_test.dart` (10) and `test/app/recovery_gateway_test.dart` (4) also pass. |
| An interrupted restore keeps a valid generation | **not met** | The switch journal and its two reconciliation tests pass. F20-E process-kill proof stays a device gate. |
| Monthly close takes under 10 minutes with test data | **not met** | No timing measurement exists. X70/X71 have widget tests and goldens only. |
| All AGENTS 4 commands pass | **met with two exceptions** | See the command table. `build_runner` is not available and integration tests did not run. |

## Screens and flows

- Built: X10, X11, X13, X14, X15, X40, X40b, X41, X41b–X41f, X42, X42b
  (bank, cash, card, deposit, loan, pension, property, vehicle, gold and
  silver), X43, X43b–X43h, X44, X46, X47, X48, X49, X50, X50b, X51, X70,
  X71, X80, X83, X86, X89, C04.
- Not built and not in v1 Phase 4: bonds, recurring deposits, the
  shares-from-work account form, X55–X58.

## Gates and open decisions

- `PF-01`, DB-A, DB-B, `T07-CIPHER-BUILD` and the T08/T11 native bindings stay
  open. No release-readiness claim is made.
- `P2-SPEND-NEXT-INCOME` and `X10-DUE-BASIS` stay open: the Home read has no
  next-income date.
- `GL-TIMELINE-HEIGHT` stays open. `X70-HERO-TIME`, `X70-STEP-ACTIONS` and
  `X71-TREND` are closed on 9 December 2026.
- `X83-SCHEDULE`, `X83-RESTORE-PROJECTIONS`, `X83-RESTORE-SCHEMA` and
  `X83-RESTORE-POINTER` stay open.
- `PRECIOUS-METAL-PRICE-SOURCE` stays open; the form records a manual price.
- `P4-SCREEN-REFS`: the screen PNG references are absent in this checkout.

## Conclusion

Phase 4 is **not accepted** yet. The base code passes every local check, and
the domain, investment, attribution, projection and returns items have
evidence. Four accept items are not met: the Home user test, the full
Appendix A screen sweep, the restore total comparison, and the close timing.
The interrupted-restore device proof also stays open.

The next steps are:

1. Add an Appendix A total comparison to the restore test.
2. Run the Home user test with five users.
3. Measure the five-step close with test data.
4. Run `flutter test integration_test` on iOS and Android, including
   `integration_test/phase4_position_test.dart` and the F20-E fault injection.
