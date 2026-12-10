# Contour — Phase 4 acceptance (position slice, 2026-12-11)

Scope: SPEC 17.1 Phase 4. Evidence was produced on macOS (Flutter test VM)
and on the iPhone 18 Pro simulator (iOS 27.0), from `main` after the P4-22
recovery and P4-03 gold and silver merges on 2026-12-09, and after the F20-E
fault matrix on 2026-12-11. No physical device or Android run is claimed.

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
| `flutter test` | pass, 2107 tests |
| `flutter test --tags golden` | pass, 389 goldens |
| `flutter test integration_test` | pass on iPhone 18 Pro simulator (iOS 27.0): 8 tests in 3 files, 1:42, including the 6 F20-E fault cases. Android not run: no Android SDK on this host. |

## SPEC 17.1 "Accept when"

| Item | State | Evidence |
|---|---|---|
| Users understand Home in 3–5 seconds | **not met** | No user test was run. The five-session kit is ready in `docs/USABILITY_HOME_TEST.md` (script, five-second questions, tasks, pass rule, privacy, result table). The item closes only after five people fill the table. |
| Every section 4 number matches the Appendix A fixture | **met** | The Section 4 sweep below lists every printed Appendix A number with its screen and its asserting test. `test/acceptance/appendix_a_numbers_test.dart` holds the printed totals and proves their arithmetic. The date-relative demo seed is not used as the fixture. |
| A recorded buy, sell and dividend match the Appendix A cost basis, realised gain and dividend totals | **met** | `test/domain/investments/event_draft_test.dart`, `sale_ledger_test.dart`, `dividends_test.dart`, `invested_test.dart`; `test/data/investments_test.dart`; `test/features/investments/c04_event_test.dart` and `c04_gateway_test.dart`. |
| Attribution adds up | **met** | `test/domain/numbers/net_worth_bridge_test.dart` and `net_worth_parts_test.dart` (the four parts add up; a missing part is Missing, never a residual). |
| Interest and contribution projections match fixtures | **met** | `test/domain/values/value_projection_test.dart` (interest, contribution, weight and price, depreciation; 26 tests). |
| TWR and XIRR fixtures pass (13.12) | **met** | `test/domain/returns/returns_test.dart`, `xirr_test.dart` and `decimal_math_test.dart`; `test/features/investments/x43g_returns_test.dart`. |
| A local snapshot restores with identical totals | **met** | `test/data/restore_totals_test.dart` writes the eight Appendix A position accounts, reads You own $197,462.26, You owe $9,640.00 and net worth $187,822.26, snapshots, adds an account, restores, and reads the same three totals. `test/data/restore_test.dart` (10) and `test/app/recovery_gateway_test.dart` (4) also pass. |
| An interrupted restore keeps a valid generation | **partly met** | The switch journal, its two reconciliation tests and the F20-E fault matrix pass on the iOS simulator (6 steps, `integration_test/phase4_restore_fault_test.dart`; plan and result sheet in `docs/RESTORE_INTERRUPTION_TEST.md`). Not run: Android (no SDK on this host) and a process kill on a physical device. |
| Monthly close takes under 10 minutes with test data | **not met** | No timed session was run. The kit is ready in `docs/TIMING_CLOSE_TEST.md` (test data, stopwatch rules, pass limit, result table). The item closes after one session under 10:00 with no help. |
| All AGENTS 4 commands pass | **met with two exceptions** | See the command table. `build_runner` is not available and the integration tests did not run on Android. |

## Screens and flows

- Built: X10, X11, X13, X14, X15, X40, X40b, X41, X41b–X41f, X42, X42b
  (bank, cash, card, deposit, loan, pension, property, vehicle, gold and
  silver), X43, X43b–X43h, X44, X46, X47, X48, X49, X50, X50b, X51, X70,
  X71, X80, X83, X86, X89, C04.
- Not built and not in v1 Phase 4: bonds, recurring deposits, the
  shares-from-work account form, X55–X58.

## Section 4 sweep

Every printed Appendix A number has a screen or gateway test with the exact
value. `test/acceptance/appendix_a_numbers_test.dart` checks the totals add
up. The demo seed is date-relative, so it is not the fixture for this table.

| Section 4 number | Appendix A | Screens | Evidence |
|---|---|---|---|
| Net worth | $187,822 | X10, X40, X40b | `test/features/home/x10_home_test.dart`, `x13_main_number_test.dart`, `x40b_about_test.dart` |
| What you own | $197,462 | X40, X40b | `test/features/wealth/fake_wealth_gateway.dart`, `test/features/home/x40b_about_test.dart` |
| What you owe | $9,640 | X40, X46 | `test/features/wealth/x46_owe_test.dart`, `x46_owe_gateway_test.dart` |
| Cash you can use | $21,450 | X10, X41d | `test/features/home/x10_home_test.dart`, `test/features/plan/x41d_cash_bank_test.dart` |
| Due before next income | $2,415 | X41d, X50b | `test/features/plan/x41d_cash_bank_test.dart`, `test/features/plan/cash_flow_gateway_test.dart` |
| Available until 1 Nov | $19,035 | X14, X41d | `test/domain/numbers/available_until_test.dart`, `test/features/plan/x41d_cash_bank_test.dart` |
| Money in | $8,200 | X10, X71 | `test/features/home/fake_home_gateway.dart`, `test/features/plan/close_summary_test.dart` |
| Spent | $4,320 | X10, X71 | `test/features/plan/close_summary_test.dart`, `test/features/plan/month_close_test.dart` |
| Kept | $3,880, 47.3% | X71 | `test/features/plan/close_summary_test.dart`, `test/golden/design/close_golden_test.dart` |
| Spent against limit | $4,320 of $5,200 | X71 | `test/golden/design/close_golden_test.dart` |
| Investments value | $129,800 | X43 | `test/features/investments/x43_investments_test.dart`, `gains_gateway_test.dart` |
| Invested | $98,200 | X43e | `test/features/investments/gains_gateway_test.dart` |
| Unrealised gain | $31,600, 32.2% | X43, X43e | `test/features/investments/x43e_gains_test.dart` |
| Realised gain | $2,140 in 2026 | X43, X43e | `test/features/investments/x43e_gains_test.dart` |
| Expected dividends | $245 | X40, X43f | `test/features/wealth/fake_wealth_gateway.dart`, `test/features/investments/dividends_golden_view.dart` |
| TWR and XIRR | 18.6%, 16.9% | X43g | `test/features/investments/x43g_returns_test.dart`, `test/domain/returns/returns_test.dart` |
| Attribution | $5,490 = 4,260 + 1,780 − 550 + 0 | X40b | `test/domain/numbers/net_worth_bridge_test.dart`, `test/features/home/x40b_about_test.dart` |
| Lowest expected balance | $4,035 on 30 Oct | X50b | `test/features/plan/x50b_cash_flow_test.dart`, `test/domain/forecast/cash_forecast_test.dart` |
| Unvested shares | $31,595 | X40, X49 | `test/features/wealth/fake_wealth_gateway.dart`, `test/app/demo_equity_test.dart` |
| Owed to you | $2,640 | X40 | `test/features/wealth/fake_wealth_gateway.dart`, `test/features/wealth/x46_owe_test.dart` |
| Loan and card | $8,400 and $1,240 | X46, X47, X48 | `test/features/wealth/x47_loan_test.dart`, `x48_card_test.dart` |
| Estimated and Missing states | Est., Expected, Missing | X40, X41f, X43 | `test/features/plan/x41d_cash_bank_test.dart`, `test/features/investments/x43_investments_test.dart` |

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

Phase 4 is **not accepted** yet. The base code passes every local check, the
Section 4 sweep and the restore total comparison have evidence, and the F20-E
fault matrix passes on the iOS simulator. Two accept items are still not met:
the Home user test and the close timing. The interrupted-restore item stays
partly met: the Android half and a process kill on a physical device were not
run.

The next steps are:

1. Run the Home user test with five users (`docs/USABILITY_HOME_TEST.md`).
2. Measure the five-step close with test data (`docs/TIMING_CLOSE_TEST.md`).
3. Run `flutter test integration_test` on Android, including
   `integration_test/phase4_restore_fault_test.dart` (no SDK on this host).
4. Run the F20-E process-kill proof on a physical device
   (`docs/RESTORE_INTERRUPTION_TEST.md`).
