# Contour — Phase 4 Tasks (Position)

Version: 2026-11-28. Status: **first screens built** (X40, X50 with the X51
day sheet, X42b). Account details, investments, Home final, month close and
recovery are planned. Scope: v1 Phase 4 only (SPEC 17.1). Authority order:
AGENTS.md, SPEC.md + docs/spec/, SYSTEM_DESIGN in
`docs/approved-architecture/SYSTEM_DESIGN.md`, DATABASE_DESIGN in
`docs/approved-architecture/DATABASE_DESIGN.md`, EXECUTION_SAFETY,
DESIGN.md + docs/design/, docs/screens/SCREENS.md, docs/flow.md +
docs/flows/USAGE_FLOWS_REFERENCE.md. Do not inspect wealthfolio/. PF-01 stays
in force. Use synthetic data only. Do not invent financial or privacy rules.

## Phase 4 scope

SPEC 17.1, "Phase 4 — Position: Home, Wealth, Investments, Plan basics,
backup":

- Accounts and all asset types with value methods, forms (X42, X42b). Account,
  Retirement, Cash and bank, Car, Term deposit, Loan and Card detail (X41,
  X41c–X41f, X47, X48). What you owe (X46). Shares from work (X49). Wealth
  (X40) with Expected and None recorded. About this number (X40b).
- Investments (X43), Holding detail (X44), Allocation by class, market,
  currency (X43b, X43c), Gains and tax (X43e), Dividends (X43f), Investment
  insights (X43h), glossary (X43j), basic Returns (X43g: XIRR, cumulative and
  annualised TWR; PERF-001), manual buy, sell and dividend events (C04),
  public market data (off by default), local and manual FX, offline state
  (X89).
- Home final (X10) and sheets (X11–X15), Calendar and Cash flow forecast
  (X50, X50b, X51), Monthly close and Month summary (X70, X71), Backup (X83).
- Accept when: users understand Home in 3–5 seconds (user test); every
  section 4 number matches the Appendix A fixture; attribution adds up;
  interest and contribution projections match fixtures; TWR and XIRR fixtures
  pass (13.12); a local snapshot restores with identical totals; an
  interrupted restore keeps a valid generation; monthly close takes under 10
  minutes with test data.

## Delivery status (2026-11-28)

- Built and tested:
  - P4-01 value projections (`lib/domain/values/value_projection.dart`, 26
    tests) and P4-01b: one number per item in Appendix A and every sample.
  - X40 Wealth: net worth hero, 1M/1Y/5Y chips, the three-series chart, the
    You own / You owe tabs with type tiles, the Not in net worth card from
    synthetic values, and the load, empty and error states. Tests:
    `test/features/wealth/x40_wealth_test.dart`, `test/app/demo_wealth_test.dart`
    plus four X40 goldens (light and dark at 1.0 and 2.0).
  - X50 Plan calendar: the month grid, flow glyphs, the before and after next
    income lists, and the X51 day sheet inside `lib/features/plan/x50_plan.dart`.
    Tests: `test/features/plan/x50_plan_test.dart` plus goldens.
  - X42b minimal account editor for a bank account, cash or credit card, with
    an inclusive opening balance (P21). The deposit form is not built.
  - X10 Home with data in the debug demo (DECISIONS `P4-HOME-DATA`). The
    release path still shows X03 until the vault composition.
  - P4-20 cash flow: the domain forecast, `StepChart`, X50b and the X50 row
    (2026-11-29). The X51 before/after rows and the dated Add wait for a dated
    payment draft.
  - P4-04 finished with X41d (2026-11-29).
  - P4-17 domain half: cumulative and annualised TWR, XIRR or period return,
    per-metric availability and the decimal fraction-power kernel
    (2026-11-29). Tests: `test/domain/returns/`. The X43g screen half stays
    open.
  - P4-14 X44 holding detail (2026-12-01): the domain lots and price series,
    the read, the screen and four goldens.
  - P4-15 X43b/c/d allocation (2026-12-01): the grouping domain, `RingChart`,
    the screen and four goldens.
- Absent and needed in this phase:
  - The account detail family is complete (X41, X41b, X41c, X41d, X41e,
    X41f); X40b, X46, X47, X48, X49 and X44 are built.
  - The whole investments model: securities, holdings, lots, investment
    transactions, realised gain, quotes and FX.
  - The X43 family, X89, X11–X15, X70 and X71 (all built after this
    28 November status; X83 is built on 9 December).
- Schema: the reference DDL already holds `accounts`, `balance_anchors`,
  `current_balance_anchors`, `securities`, `price_quotes`, `current_quotes`,
  `manual_quotes`, `fx_observations`, `holdings`, `investment_transactions`,
  `lots`, `lot_allocations`, `position_observations`, `month_closes`,
  `close_revisions`, `local_jobs` and `attachment_manifests`
  (`lib/data/db/schema/reference_schema.dart`). Schema version 10 adds
  `valuation_rules`, `card_details` and `loan_details`. Phase 4 adds typed
  reads and writers; it does not add a second model.
- Unchanged and not closed by Phase 4: `PF-01`, DB-A, DB-B,
  `T07-CIPHER-BUILD`, T08/T11 native bindings, `P21-UNWIRED-GATEWAY`.

## Start state (Phase 3 PDF slice, 2026-11-23)

- Accepted slice: `docs/PHASE3_ACCEPTANCE.md`; DECISIONS `P3-PDF-SUBSET`.
  CSV, Excel, OFX, QIF, CAMT.053, MT940, QR, receipt photo, holdings
  screenshot, share intake and `G03` are deferred with no route.
- `P3-32` (full phase acceptance) stays planned and deferred.
- Test state (measured 2026-11-28): `flutter test` 1200 pass; golden tests
  221 pass; `dart format`, `flutter analyze`, `custom_lint`,
  `check_tokens` and `check_contrast` (545 pairs) pass.
- Present and reusable: `lib/data/repositories/accounts.dart` (anchors,
  Missing, inclusive cut-off), `lib/app/wealth_gateway.dart` (net worth,
  own and owe, change), `lib/app/plan_gateway.dart` (Expected occurrences to
  45 days), `lib/domain/periods/` (period maths, budget month),
  `lib/domain/numbers/` (net worth target, wealth change), the imported
  balance anchors, the Inbox, and the whole `lib/design` set (charts,
  `TypeTile`, `SymbolCalendar`, `GaugeMeter`, `CapsuleMeter`).

## Correction gates this phase needs

A gate is prerequisite documentation work, not user approval. Land the
documentation change in its own pull request before dependent feature code
(USAGE_FLOWS "Implementation handoff" step 1; AGENTS 9). Status comes from
the gate table in `docs/flows/USAGE_FLOWS_REFERENCE.md`.

| Gate | Blocks in Phase 4 | Status | Task |
|---|---|---|---|
| `G03` Investment events | Holdings, lots, sales, position observations, X44 and all returns | Closed 2026-11-29 (`CLOSED-G03`) | P4-11 |
| `G04` Basic returns | X43g XIRR/TWR; PERF-001 corrects SPEC 4.5, 6.7, 13.12, 17 and DESIGN X43/X43g/X43j together | Closed 2026-11-29 (`CLOSED-G04`) | P4-17 |
| `G09` Goals and expected values | Vest expectations at today's price (X49); goals and target mix stay v1.1 | Expectation part closed 2026-11-29 (`CLOSED-G09-EXPECTED`); goals stay v1.1 | P4-09 |
| `G10` Month close | X70/X71 revisions, coverage and evidence pins | Closed 2026-12-02 (`CLOSED-G10`) | P4-21 |
| `G11` Local recovery | X83 generations, attachment and key leases, atomic switch | Closed 2026-12-02 (`CLOSED-G11`) | P4-22 |
| `G14` Financial definitions | The four-part net worth bridge and the dated fixtures behind every section 4 number | Closed 2026-11-22 for the bridge and calculator definitions; the dated fixture is still needed | P4-10, P4-23 |

`G01`, `G02`, `G05`, `G06`, `G12`, `G13` stay closed and are used here as
written. `G07` is closed for voice only. `G08` holds: no mail connector.

## Planning gaps recorded in DECISIONS

These are decisions the sources do not settle. They go to
`docs/DECISIONS.md` "Open questions" with the preferred option when their
task starts:

- `CONTROL-ROW-SCOPE` — the X40 You own / You owe tabs and the X43 card
  controls may count as a second control row (SCREENS X40, X43; SPEC 3.3).
- `ADD-CONTROL-SCOPE` — X40 shows "None recorded" tiles that open Add. Check
  them against the one-add-control rule.
- `NW-ABOUT-ENTRY` — SPEC 4.7 leaves the entry point to X40b open. X10 and
  X40 show no (i) button.
- `REGULAR-INVEST` — the X43 "Regular investments" card needs a meaning the
  sources do not define.
- `NW-TARGET-PACE` — the "At +$X a year · [year] · Est." row needs a wording
  and an Est. rule. Goals ship in v1.1; the target line is only drawn when a
  target record exists.
- `TREE-TARGETS` — small treemap tiles can be under 44 pt. List is the full
  accessible path until decided.
- `P4-SCREEN-REFS` — `docs/screens/*.png` are absent in this checkout.
  Screens are built from `docs/screens/SCREENS.md`; record this per screen as
  Phase 2 and 3 did.
- `P4-VALUE-METHOD-BASIS` — decided 28 Nov 2026. The fixture regeneration it
  needs is P4-01b.
- `P4-RULE-STORAGE` — decided 28 Nov 2026. Schema version 10 holds the
  value rule, card details and loan details.
- `X41E-LOAN-LINK` — recorded 29 Nov 2026 with X41e. The car shows its value
  only and the loan row shows Missing. The link needs a "Linked asset" field
  in the loan form (no schema change: `loan_details.linked_asset_id` exists)
  and a SPEC 6.6 change in its own pull request, with X47 (P4-06).

## Order and parallel tracks

- Track A — accounts and wealth: P4-01, P4-01b, P4-02, P4-02b, then P4-03 to
  P4-08. P4-09 follows P4-11; P4-10 follows P4-18.
- Track B — investments: P4-11 to P4-17, then P4-24. Starts with the P4-11
  domain model. P4-09 needs P4-11.
- Track C — forecast and Home: P4-20 (needs P4-04), then P4-18 (needs
  P4-20), then P4-19 and P4-10.
- Track D — close and recovery: P4-21 (needs P4-18 and P4-20), then P4-22
  (`G11`).
- P4-01b lands after P4-01 and before P4-23.
- P4-23 runs last.

Shared files (`router.dart`, `tokens.json`, `pubspec.yaml`, database schema,
`docs/DECISIONS.md`) change in small separate pull requests (AGENTS 10).

## Tasks

### P4-01 — Value methods and projections (domain)

- Objective: build the pure projection for each value method and the rule
  that a new real value restarts the projection. Refs: SPEC 4.3–4.5, 9.2;
  SPEC 6.6; DATABASE_DESIGN 4.1; SCREENS X41c–X41f; DECISIONS
  `P4-VALUE-METHOD-BASIS`.
- Depends on: none (basis decided 28 Nov 2026). Blocks P4-02 to P4-08, P4-10
  and P4-11.
- Owner: Domain builder. Files allowed: `lib/domain/values/*`,
  `lib/core/`, `test/domain/values/*`.
- Contract: methods `marketPrice`, `interest`, `contribution`, `weightPrice`,
  `manual`, `depreciation`, `capitalAccount` (SPEC 9.2). Inputs are a real
  value, its date, a rule and a `LocalDate` "as of". Outputs are real,
  estimated (with the method named) or unavailable with a reason. No
  `DateTime.now()`, no `double`, no advice words. The basis is SPEC 9.2:
  actual days, 365-day year, the selected compounding, one half-even round,
  a stop at maturity.
- Acceptance: deposit $10,000 at 4.1% monthly gives $10,278 on 13 Oct 2026
  and $10,312 at maturity; simple interest gives $10,272.96; pension $22,700
  plus $500 a month plus 5% a year gives $23,933.95; depreciation stops at
  zero; a leap day counts once; a missing price or rate is unavailable,
  never zero.
- Evidence: `test/domain/values/value_projection_test.dart` (26 tests).
  Reviewer: product and finance.

### P4-01b — Regenerate the Appendix A value fixtures (done)

- Objective: align Appendix A and the screen samples with the decided basis.
- Refs: SPEC 4.7, 9.2; Appendix A in `docs/spec/spec-calculation.md`;
  DECISIONS `P4-VALUE-METHOD-BASIS`; SCREENS X10, X40, X41b–X41f, X42b;
  `docs/spec/spec-widgets.md`.
- Depends on: P4-01. Blocks P4-23. Owner: Planner + design owner for the
  goldens. Files allowed: SPEC and SCREENS documents, `docs/DECISIONS.md`,
  feature test fixtures, `test/golden/*`.
- Contract: one number per item, used everywhere. Retirement $23,934 and
  its growth +$234; deposit $10,278 and its interest +$278; maturity stays
  $10,312; what you own $197,462; net worth $187,822. Shift the earlier
  levels by the same −$78 so every change stays: 30 September close
  $182,332, 12-month start $170,922, 1-month start $181,222. Keep the
  monthly bridge with Values $0. The net worth target becomes $812,178 to
  go and $4,778 a month. Update every screen sample, widget sample and test
  constant, and regenerate the goldens.
- Status: done 2026-11-28 (this change).
- Acceptance: every section 6 total comes from Appendix A; the attribution
  adds up; no test constant keeps the old values; all AGENTS 4 commands pass
  and every changed golden is checked.
- Evidence: the document diff, the test list and the regenerated goldens.
  Reviewer: product and finance + design and accessibility.

### P4-02 — Account and asset reads (data) (done for reads and create)

- Objective: typed reads for the account list, its type, value method and
  details, plus the writes for a new account with its dated value.
- Refs: SPEC 9.2; DATABASE_DESIGN 4.1–4.3; DECISIONS `CLOSED-G01`.
- Depends on: P4-01. Blocks P4-03 to P4-10.
- Owner: Data builder. Files allowed: `lib/data/repositories/accounts.dart`,
  `lib/data/repositories/valuations.dart`, `test/data/*`, `lib/data/db/`.
- Contract: one read model per screen family: account row, method details
  (card, loan, grant, deposit), current value with its state and date, and
  the inclusion and liquidity switches. Authored writes go through the single
  command writer with `ChangeLog` and revision bumps (AGENTS 6.5).
- Acceptance: F10-A to F10-E pass; a liability is stored signed and shown
  positive; a card credit and an overdraft keep their signs; a value edit
  restarts the estimate; an unknown value is Missing; no query feeds totals
  without an Appendix A test.
- Evidence: repository tests with Appendix A data and a migration note (no
  schema change expected). Reviewer: product and finance + privacy and
  security.
- Status: reads and account create are done (2026-11-28):
  `AccountRepository.findById` returns the account row, its institution and
  its value at the read date; `planCreateAccount` stores the institution,
  ownership share, minimum balance and overdraft limit. Tests:
  `test/data/account_detail_test.dart` (5). The value method has no storage;
  see `P4-RULE-STORAGE` and P4-02b.

### P4-02b — Value-rule and account-detail storage (data) (done)

- Objective: add the tables that hold the value method, card details and loan
  details, so a saved account reopens with its rule.
- Refs: SPEC 9.2; DATABASE_DESIGN 4.1; DECISIONS `P4-RULE-STORAGE`.
- Depends on: the `P4-RULE-STORAGE` decision; P4-01. Blocks P4-03, P4-04.
- Owner: Data builder. Files allowed: `lib/data/db/migrations/v010_*.dart`,
  `lib/data/db/migration.dart`, `lib/data/repositories/accounts.dart`,
  `test/data/migration_010_test.dart`, `test/data/*`.
- Contract: one authored row per account per method family, with UUID v7,
  timestamps, soft delete and revision; parameters as bounded JSON; the last
  real value and date; a method enum that matches SPEC 9.2. A new real value
  restarts the estimate (P4-01). Card and loan details hold the SPEC 9.2
  fields. The migration is additive and runs inside the existing transaction.
- Acceptance: a fresh vault and an upgraded version 9 vault both hold the
  tables; a rule round-trips; a second rule for one account replaces the
  first through a command; a deleted account keeps its rule row soft-deleted;
  the migration test uses a version 9 fixture; all AGENTS 4 commands pass.
- Evidence: migration test, repository tests. Reviewer: product and finance +
  privacy and security.
- Status: done (2026-11-28). Schema version 10 adds `valuation_rules`,
  `card_details` and `loan_details`; the rule round-trip is in
  `AccountRepository.ruleFor` and `planSaveRule`. Tests:
  `test/data/migration_010_test.dart` (3); the rule tests in
  `test/data/account_detail_test.dart`.

### P4-03 — Add, choose type and the typed forms (X42) (in progress)

- Objective: wire the type chooser and the shared form family for each
  asset type listed in SPEC 6.6.
- Refs: SCREENS X42, X42b; SPEC 5.3, 6.6; flows F10.
- Depends on: P4-02. Blocks P4-04.
- Owner: Feature builder. Files allowed: `lib/features/wealth/*`
  (X42, the form family), `lib/features/accounts/*`, l10n, one route group,
  `test/golden/*`.
- Contract: type list as SPEC 6.6 (Cash, Investments, Retirement, Deposits,
  Things, You owe, Other) with counts as meta. Each type opens its form with
  the required and optional fields in the SPEC 6.6 table. Save writes the
  account, its dated value and its method in one command. Cancel writes
  nothing. X42b keeps the amount-first reference look.
- Acceptance: each type saves and reopens with its value; a missing required
  field blocks Save with a factual message; the type list matches the
  SPEC 6.6 groups; goldens at 1.0 and 2.0, light and dark.
- Evidence: widget tests per type, goldens, F10-A. Reviewer: product and
  finance + design and accessibility.
- Status (2026-11-28): the type model and the deposit save path are done.
  - `AccountKind` now holds the full SPEC 6.6 type set with the authored
    database value, the seven groups and the liability flag. The three
    gateways map a stored type through `AccountKind.fromDatabase`.
  - `DepositSetup` and `DepositGateway.createDeposit` write the account, the
    inclusive anchor and the `interest` rule with bounded JSON parameters in
    one commit. Tests: `test/features/accounts/account_setup_vault_test.dart`
    (two new cases).
  - The X42 chooser is built with the groups Cash, Retirement, Deposits,
    Things, You owe and Other. It shows the account count per group and
    returns the chosen type.
  - The X42b deposit form is built (`x42b_deposit_editor.dart`,
    `deposit_setup_controller.dart`): amount, name, rate per year, interest
    added, start, maturity, renewal and the locked cash switch. The preview
    reads the P4-01 projection (value today, interest so far, value at
    maturity). Tests: `x42b_deposit_editor_test.dart` (8) and four goldens.
  - The X42b pension form is built (`x42b_pension_editor.dart`,
    `pension_setup_controller.dart`): statement value, name, monthly
    contribution, employer part, rate and statement date.
    `PensionGateway.createPension` writes the account, the statement anchor
    and the `contribution` rule, with the statement day as the contribution
    day (Appendix A). A contribution without a rate blocks Save. Tests: the
    form (7), two vault cases, and four goldens.
  - The X42b card form is built (`x42b_card_editor.dart`,
    `card_setup_controller.dart`): owed balance, name, limit, statement day,
    due day, paying account, annual fee and date. `CardGateway.createCard`
    writes the account, the owed anchor and the `card_details` row. The
    minimum comes from each statement (DECISIONS `P4-CARD-MINIMUM-RULE`).
    Tests: the form (6), one vault case, and four goldens.
  - The X42b loan form is built (`x42b_loan_editor.dart`,
    `loan_setup_controller.dart`): amount left, name, EMI, rate, rate type,
    EMI day, original amount, lender, end date and paying account.
    `LoanGateway.createLoan` writes the account, the owed anchor and the
    `loan_details` row with the decimal rate. `SCHEMA-LOAN-RATE` fixed the
    rate check first. Tests: the form (6), two vault cases, and four goldens.
  - Status (2026-12-09): the gold and silver form is built
    (`precious_metal_setup_controller.dart`,
    `x42b_precious_metal_editor.dart`): weight, unit, purity, an optional
    price per unit, the value today from the P4-01 projection, and the net
    worth switch. `PreciousMetalGateway.createPreciousMetal` writes the
    account, the optional anchor and the `weightPrice` rule in one command
    (DECISIONS `PRECIOUS-METAL-FORM`). X42's Investments group now holds
    Broker account and Gold and silver. Tests: the draft (5), the vault
    (2), the widget (5) and four goldens.
  - Remaining: bonds and recurring deposits (data model open,
    SPEC-SYNC-001), and the shares-from-work account form (P4-09).

### P4-04 — Account detail family (X41, X41c–X41f, X41b)

- Objective: build the five account detail screens and the update-value
  sheet.
- Refs: SCREENS X41, X41b–X41f; SPEC 6.6; flows F10 step 4.
- Depends on: P4-03. Blocks P4-05 to P4-08.
- Owner: Feature builder. Files allowed: `lib/features/accounts/*`,
  `lib/features/wealth/*` (rows that open them), l10n, routes, goldens.
- Contract: one template per kind. Checking shows recorded balances only (a
  day without a record is not zero), the last 30 days, the two switches,
  payments due from the account, recent payments and the last statement.
  Retirement shows the last statement as a solid point and the rule estimate
  as a dashed line, and the parts add up to the change. Cash and bank shows
  Available until [date] and the until-next-income chart. Car shows value and
  loan left on one scale. Deposit shows the term bar and maturity. X41b
  saves a real value and date and restarts the estimate.
- Acceptance: F10-B to F10-E pass; the estimates restart; Missing and Est.
  labels follow SPEC 4.9; the X41b cancel keeps the old value; goldens.
- Evidence: widget tests with Appendix A values, goldens, one test per state.
  Reviewer: product and finance + design and accessibility.
- Status (2026-11-28): the checking detail and the update-value sheet are
  built.
  - `AccountRepository` gains `currentAnchor` and `valueSeries` (the selected
    anchor date, each date with a posting, and the read date; no point for a
    day without a record) and `planUpdateFlags`.
  - `AccountDetailGateway` and `SqlAccountDetailGateway` read the account,
    the series and the newest postings, and write a real value (a new anchor
    that supersedes the old) and the two switches.
  - X41 is built (`x41_account_detail.dart`): hero with the value or Missing,
    the last-30-days chart, the two switches, Recent (with All payments) and
    the Update value row. X41b is built (`x41b_update_value_sheet.dart`):
    amount, value date, Save value and Cancel; Cancel writes nothing.
  - X41c is built (`x41c_retirement.dart`,
    `retirement_detail_controller.dart`): the estimated value with Est.,
    the statement dot and the dashed rule estimate, the parts of the change
    (last statement, added since, growth) and the rule. The parts come from
    `contributionSplit`, so last value + added + growth = the value.
    `LinePoint` gains `dashed` and `marker` for the estimate line. Tests:
    the form (4), two vault cases, the split (3), and eight goldens.
  - X41f is built (`x41f_deposit.dart`, `deposit_detail_controller.dart`):
    the estimated value with Est., the term card with the term bar from the
    start to the maturity, the parts (put in, interest so far, at maturity)
    and the rule with Rate and Matures. `AccountDetailGateway.loadDeposit`
    reads the anchor, the `interest` rule and the P4-01 projection; the
    estimate restarts from a new real value. Tests: the screen (4), two
    vault cases, and four goldens.
  - X41e is built (`x41e_car.dart`, `vehicle_detail_controller.dart`): the
    estimated value with Est., the estimate chart from the last valuation,
    the value facts and the depreciation rule. `AccountDetailGateway` gains
    `loadVehicle`, which reads the anchor, the `depreciation` rule and the
    P4-01 projection. The X42b vehicle form is built
    (`x42b_vehicle_editor.dart`, `vehicle_setup_controller.dart`) and
    `VehicleGateway.createVehicle` writes the account, the valuation anchor
    and the rule. The loan part of "Value and loan" shows Missing
    (DECISIONS `X41E-LOAN-LINK`). Tests: the screen (4), the draft (3), the
    save (3), two vault reads, and eight goldens.
  - X41d is built (`x41d_cash_bank.dart`, `cash_accounts_controller.dart`):
    the cash you can use hero, the available-until row, the step chart of
    every cash account, the lowest/due/income facts and the account rows.
    `CashFlowGateway.loadAll` reads every cash account, and `StepChart` now
    takes several series with held points. DECISIONS `X41D-ACCOUNT-ROLE`.
    Tests: the domain cash arithmetic (7), three `loadAll` gateway cases, the
    screen (3), and four goldens.
  - Remaining: the retirement type tiles (SPEC-SYNC-001), the paying-account
    rows, and the X14 sheet (P4-18) behind the available card. Payments due
    and the last statement wait for the expected reads and the import path.

### P4-05 — What you owe (X46)

- Objective: the owed total, loans, cards and the empty other type.
- Refs: SCREENS X46; SPEC 6.6; flows F10 step 1.
- Depends on: P4-04. Blocks P4-07.
- Owner: Feature builder.
- Contract: total from liability balances; split bar with largest-remainder
  shares; payments a month and interest and fees from recorded payments;
  loan gauge (paid off, left, borrowed); card facts (full, minimum, paying
  account after payment, limit used); "None recorded" other tile with the
  caption.
- Acceptance: the Appendix A figures match; an empty type shows None
  recorded; the row opens X47 or X48; goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance + design.
- Status (2026-11-29): built (`x46_owe.dart`, `owe_models.dart`,
  `SqlOweGateway`). The owed total, the split bar with largest-remainder
  shares, the debt facts, one loan card with the `RingMeter` paid-off gauge,
  one card card with the statement and limit bar, and the empty other type.
  `AccountRepository.latestCardStatement` and
  `PaymentReadRepository.feeTotal` are new reads. `ChartMark.debt` maps the
  existing `data.debt` token. DECISIONS `X46-DEBT-FACTS`. Tests: the gateway
  (3) with the Appendix A debts, the screen (4), and four goldens.
- Remaining: the loan and card rows open X47 and X48 when P4-06 and P4-07
  land; the interest part of "Interest and fees" waits for the P4-06
  schedule.

### P4-06 — Loan detail (X47)

- Objective: the amortisation schedule and the next payments.
- Refs: SCREENS X47; SPEC 6.6, 13.7, 13.16; flows F10.
- Depends on: P4-05.
- Owner: Feature builder with Domain builder for the schedule.
- Contract: exact monthly schedule from the rate, EMI and day; principal and
  interest split; left after each EMI; last EMI date; paid from and full
  schedule links. No rounding drift: the final EMI clears the balance.
- Acceptance: 13.16 and the four X47 sample rows match; a floating rate
  with a reset date does not invent a new schedule; goldens.
- Evidence: schedule unit tests, widget tests, goldens. Reviewer: product and
  finance.
- Status (2026-11-29): built. `lib/domain/loans/loan_schedule.dart` builds the
  exact monthly schedule (one round of the interest to the minor unit, the
  final EMI clears the rest, a cap and a `clears` flag for an EMI that does
  not repay). DECISIONS `X47-SCHEDULE-ROUNDING` records the whole-dollar
  sample rows and the interest-paid gap. `X47Loan` shows the hero, the
  `RingMeter` gauge, the rate/interest/prepayment facts, the next four
  payments with the left balance and the paid-from and full-schedule rows.
  `OweGateway.loadLoan` is the read; X46's loan row opens it. Tests: the
  schedule (11), the screen (3), and four goldens.
- Remaining: "Try an extra payment" waits for Tools (X59, v1.2); the full
  schedule row has no target until the calendar shows a schedule (X50).

### P4-07 — Card detail (X48)

- Objective: the statement view of one card.
- Refs: SCREENS X48; SPEC 6.6, 9.2; flows F10.
- Depends on: P4-05.
- Owner: Feature builder.
- Contract: full amount and minimum from the statement record; due date and
  days; paying account after payment; limit used with new spending since the
  statement; statement close, interest, fees, annual fee, instalment plans.
  "Pay this card" opens the transfer form.
- Acceptance: a card credit stays positive-owed; the limit bar uses percent
  tokens; missing statement shows Missing, never 0; goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance + design.
- Status (2026-11-29): built. `CardOwe` gains the statement close date, the
  new spending and the card fees; `PaymentReadRepository.spendingTotal` is a
  new read and `feeTotal` takes an account. `OweGateway.loadCard` returns the
  card with its recent payments. `X48Card` shows the hero with the due line,
  the statement facts, the limit bar with the new spending and the limit left,
  the close/interest/annual-fee/instalment rows, Pay this card and Recent.
  X46's card row opens it. Tests: the screen (4) and four goldens.
  DECISIONS `X48-CARD-GAPS`.
- Remaining: instalment plans and the preselected transfer target.

### P4-08 — Wealth completion (X40)

- Objective: complete X40 to the SPEC 6.6 contract.
- Refs: SPEC 6.6; SCREENS X40; DECISIONS `CONTROL-ROW-SCOPE`,
  `ADD-CONTROL-SCOPE`; flows F10.
- Depends on: P4-04 to P4-07. Blocks P4-10.
- Owner: Feature builder. Files allowed: `lib/features/wealth/*`,
  `lib/app/wealth_gateway.dart`.
- Contract: type totals from the account records (not demo values); the
  type facts; the Expected card (unvested shares at today's price, owed to
  you, dividends next 6 months); tile taps to their screens; empty types with
  the Add route. Resolve `CONTROL-ROW-SCOPE` and `ADD-CONTROL-SCOPE` first.
- Acceptance: every type total equals the sum of its accounts; Expected
  items never enter the totals; a missing account makes its type Missing;
  goldens at 1.0 and 2.0.
- Known gaps at P4-01b (28 Nov 2026): the type facts read "[n] accounts"
  instead of the SCREENS facts ("401(k) · Est.", "Est. · 12 Nov"); the period
  chips clip at the right edge at 2.0 text scale. Fix both here.
- Evidence: widget tests, goldens, one test per state. Reviewer: product and
  finance + design.
- Status (2026-11-29): built. `SqlWealthGateway` groups every account by its
  SPEC 6.6 type (cash, investments, retirement, deposits, car, property, gold,
  bonds, other; loans, cards and other owed) and reads one fact per type:
  the account count, "Est." (a rule), "Est. · [maturity]" (a deposit), the due
  date (a card statement) or the payments left (the P4-06 schedule). A Missing
  balance makes its type Missing. `WealthType` carries the fact and the single
  account id, and the tile opens that account's detail (X41, X41c, X41f, X41e,
  X47, X48); an empty type opens the Add chooser. The owe tab gains the
  "What you owe" row that opens X46. `ChipRow` gains `wrap`, used above 1.3
  text scale, so the chips no longer clip at 2.0. DECISIONS
  `CONTROL-ROW-SCOPE` and `ADD-CONTROL-SCOPE` are resolved. Tests: the type
  totals, the Missing type and the deposit maturity (3 vault cases), plus the
  updated goldens (four X40).
- Remaining: the Expected card keeps its synthetic demo values until the vest,
  money-lent and dividend modules exist (P4-09, P4-16); an investment, gold,
  bond or property type has no detail screen yet.

### P4-09 — Shares from work (X49)

- Objective: grants, vest schedules and the Expected view.
- Refs: SCREENS X49; SPEC 6.6, 9.5; flows F13; `G09` (expectation part).
- Depends on: P4-08 and the security model (P4-11). Blocks P4-23.
- Owner: Feature builder with Data builder for the grant tables.
- Contract: up to 12 months of vests and share purchases at today's price
  with "Est."; past vests never become owned holdings without confirmation;
  an Inbox item appears on the vest date; unvested, tax withheld and share of
  net worth. No pension or broker connection.
- Acceptance: F13-A to F13-D pass; a repeated generation makes no duplicate;
  withholding and net shares reconcile; goldens.
- Evidence: widget tests, repository tests, goldens. Reviewer: product and
  finance + privacy and security.
- Status (2026-11-30, ninth step): the X49 screen is built.
  - `EquityRepository` and schema version 11 hold the grant, the schedule and
    the events; `lib/domain/wealth/equity_expected.dart` gives the Expected
    events and their value at today's price.
  - `EquityGateway` prepares the view: price, 12-month list, unvested shares,
    tax withheld in the year, held shares and share of net worth.
  - X49 shows the hero with Est., the Coming list, the facts and the Confirm
    card. A missing price is Missing. DECISIONS `X49-HERO`, `X49-COLUMNS`.
- Status (2026-11-30, tenth step): the route, the entry and the generation
  are built.
  - Route `/x49` with the Equity section; the X40 "Unvested shares" row opens
    it (DECISIONS `X49-ENTRY`). The release path keeps the unavailable state.
  - `confirmationDates` and `EquityRepository.planPassedEvents` create one
    `toConfirm` event per passed schedule slot and no row for a date that
    already has one (F13-B). `planCreateEvent` now stores the `status` it
    validates, so a generated row is not silently `upcoming`.
  - `vestScheduleSlots` is one shared slot read for the gateway and the
    generator.
  - The demo seeds an RSU grant on the brokerage account and runs the
    generator (DECISIONS `X49-DEMO-GRANT`); the demo menu lists X49.
  - Remaining: the X42b grant form and its X42 entry (DECISIONS `X49-ENTRY`);
    the X60 Inbox row for a passed date (DECISIONS `X49-INBOX-ROW`); the
    stacked columns (`X49-COLUMNS`).

### P4-10 — About this number (X40b)

- Objective: the attribution sheet behind the net worth number.
- Refs: SPEC 4.7; SCREENS X40b; DECISIONS `P2-TRANSFER-BOUNDARY`,
  `NW-ABOUT-ENTRY`; flows F02.
- Depends on: P4-08 and P4-18. Blocks P4-23.
- Owner: Feature builder with Domain builder for the bridge.
- Contract: four parts (kept, markets, currency, values) on one period and
  cut-off; hide a zero part; a missing part marks the attribution Missing; a
  boundary transfer marks it Missing until a part is defined. Entry point per
  `NW-ABOUT-ENTRY`.
- Acceptance: the parts add up to the total change on Appendix A; no
  residual fill (NUM-001); Missing never shows 0; goldens.
- Evidence: domain tests, widget tests, goldens. Reviewer: product and
  finance.

### P4-11 — Investments model (domain and data)

- Objective: holdings, lots, investment transactions, realised gain and
  position observations.
- Refs: SPEC 4.5, 9.4; DATABASE_DESIGN 4.4–4.6; flows F11, F12; `G03`.
- Depends on: P4-01. Blocks P4-12 to P4-17.
- Owner: Domain builder + Data builder, two pull requests in this order.
- Contract: average cost first (FIFO per account later); buy fees and taxes
  in cost basis; sale proceeds less fees and cost; realised gain fixed at
  the sale; split, transfer, vest, ESPP and dividend types; exact quote
  precision; a position observation never invents trades or cost.
- Acceptance: Appendix A totals; F11-B (100 to 121 over 730 days gives 21%
  total and 10% annual); F12-A to F12-E; a duplicate observation is
  idempotent; incomplete broker rows stay drafts.
- Evidence: domain tests with 13.12 fixtures, repository tests. Reviewer:
  product and finance + privacy and security.
- Status (2026-11-29): the `G03` gate is closed (DECISIONS `CLOSED-G03`). The
  domain half is built in `lib/domain/investments/`:
  - `position.dart`: the average-cost engine over the eight transaction
    types. Buy fees and taxes stay in cost; a sale's fees and tax reduce its
    proceeds; the realised gain is fixed at the sale; a split changes the
    quantity only; an in-kind transfer keeps the basis; a vest adds shares at
    the vest value; a dividend changes no position. A missing price leaves the
    value Missing. Tests: 11, including the Appendix A VTI and NVDA values.
  - `position_observation.dart`: an observation carries quantity or value
    only, never cost; a repeated source identity is dropped (F12-A, F12-B);
    the latest observation per security wins. Tests: 7.
  - `lib/data/repositories/investments.dart`: the typed reads and prepared
    writes over `securities`, `holdings`, `investment_transactions` and
    `position_observations` (security by id and by symbol, holdings for an
    account, transactions and checkpoints per holding, and a source-identity
    check). A security requires an exchange (the schema does), a checkpoint
    requires a quantity, and a missing checkpoint stores no value. Tests: 6
    vault cases, including the exact decimal price, the three-way round-trip
    and the repeated source identity.
  - Remaining: `lots` and `lot_allocations` stay derived outputs of the
    calculation generation (DATABASE_DESIGN 4.6), so no writer is added for
    them here. The Appendix A portfolio fixture lands with the X43 read
    (P4-13). F12-C to F12-E need the import and settlement paths
    (P4-14, Phase 3).

### P4-12 — Prices, FX and the offline state (X89)

- Objective: local/manual FX, the off-by-default public price path and the
  stale-price state.
- Refs: SPEC 12, 4.1, 4.9; SYSTEM_DESIGN 11; SCREENS X89; flows F19.
- Depends on: P4-11. Blocks P4-13, P4-17.
- Owner: Data builder + Feature builder for X89.
- Contract: network only in `lib/data/prices/`; quotes and metadata encrypted
  with provider, timestamp, currency and precision; a failed update keeps the
  last quote and date; a missing rate makes dependent totals Missing; older
  rate marks Estimated. X89 keeps the caller period and shows last prices and
  "Today's change Missing", never +$0.
- Acceptance: no request while the switch is off; no request during import;
  a wrong or missing rate never becomes zero; the offline banner and Est.
  labels match SPEC 4.9; goldens.
- Evidence: fake gateway tests, network policy test, goldens. Reviewer:
  privacy and security + product and finance.
- Status (2026-11-29): the data and rule half is built.
  - `lib/domain/prices/market_inputs.dart`: the dated selection rule. A rate
    on the item date is Real; the nearest earlier rate is Estimated; a price
    older than the last market close is Estimated; no value on or before the
    date is Missing. A later value is never used. Tests:
    `test/domain/prices/market_inputs_test.dart` (10).
  - `lib/core/money.dart` gains `Money.convertTo(Currency, Decimal rate)`:
    conversion at the dated rate, half-to-even to the target minor units, a
    same-currency no-op, a rejected zero or negative rate. Tests: five cases
    in `test/core/money_test.dart`.
  - `lib/data/repositories/prices.dart`: typed reads and prepared writes for
    `manual_quotes` and `fx_observations`. The read takes the newest row on or
    before the date; the pair is directional; a missing row is null; a zero
    or negative price or rate and a same-currency pair are rejected. Tests:
    `test/data/prices_test.dart` (12).
  - The public path stays off: `GatewayOffStub` is the only market-data
    implementation and no public `price_quotes` row is written (DECISIONS
    `P4-PRICES-FX`, `P4-PRICE-PROVIDER`).
  - X89 is built (2026-11-29): the estimate `StatusBanner`, the estimated
    value, the price facts and the manual source. The screen is reachable
    from the X43 Prices row. Tests:
    `test/features/investments/x89_offline_prices_test.dart` (5) plus four
    goldens and four hidden goldens. DECISIONS `X89-OFFLINE-STATE`. The
    provider wording from SCREENS waits for `P4-PRICE-PROVIDER`.
  - Remaining: the last market close needs `P4-MARKET-CLOSE`; the public
    provider wording and the "When online" next update wait for
    `P4-PRICE-PROVIDER`.

### P4-13 — Investments hub (X43)

- Objective: the value hero, holdings card, currency card, gain card and
  rows.
- Refs: SPEC 6.7; SCREENS X43; flows F11.
- Depends on: P4-11, P4-12. Blocks P4-14 to P4-17.
- Owner: Feature builder.
- Contract: chips 1D/1M/1Y/All (default 1D); change = value less money put
  in, percent = TWR; cost-basis dashed line; facts; Holdings · Sectors ·
  Markets with Bubbles · List · Tree; filter and sort; sold status; currency
  card; total gain with the three parts. Resolve `REGULAR-INVEST` and
  `TREE-TARGETS` first. Write nothing financial.
- Acceptance: F11-A (exact dates across cards, chart and table), F11-C to
  F11-F; hidden amounts in List only; every bubble has a spoken label;
  goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance + design
  and accessibility.
- Status (2026-11-29): the value foundation is built.
  - `lib/domain/investments/valuation.dart`: one holding valued in the main
    currency as quantity × price × FX, with one half-to-even round. A missing
    price or rate is Missing, never zero; a held Missing holding makes the
    total Missing; a zero-share holding is not held; an empty portfolio is
    None recorded. Tests: `test/domain/investments/valuation_test.dart` (14),
    including the Appendix A 12-holding total $129,800.26 and the INR/TWD
    cases.
  - `lib/domain/prices/exchange_rate.dart`: one directional pair with exact
    conversion; a pair that does not cover both currencies converts nothing.
  - `lib/data/repositories/portfolio.dart`: the holding read with its
    security, authored transactions, newest local quote and the FX pair in
    either direction. Tests: `test/data/portfolio_test.dart` (5).
  - The Appendix A cash row is not read yet: cash in an investment account
    comes from the account balance and is added once (next step).
  - Remaining: the portfolio gateway (quantity from the position engine,
    today's change, facts), the Appendix A demo fixture, the X43 screen with
    its charts and the X89 screen. `REGULAR-INVEST`, `TREE-TARGETS` and
    `ALL-BASIS` stay open for the screen. No golden changed in this step.
- Status (2026-11-29, second step): the X43 screen is built.
  - `lib/app/portfolio_gateway.dart`: `SqlPortfolioGateway` reads the vault
    holdings and the investment account balances, and `preparePortfolio`
    (pure) values the holdings, adds each account's cash once and prepares
    the facts. Tests: `test/features/investments/portfolio_gateway_test.dart`
    (10), including the Appendix A $129,800.26, the cash difference and the
    currency split.
  - `lib/features/investments/x43_investments.dart`: the hero with the
    1D/1M/1Y/All chips, the caption, the facts (Unrealised and Realised
    Missing until the cost basis lands), the holdings list with each value and
    today's change, and the By currency card. Route `/x43`; the X40
    Investments tile opens it. Tests: `x43_investments_test.dart` (7) plus
    four goldens and four hidden goldens.
  - Largest follows the value (VTI 29.3%), not the SCREENS sample; the
    conflict is recorded (`X43-LARGEST`). Periods other than 1D are Missing
    (`X43-PERIOD-HISTORY`). The holdings card is List only (`X43-VIEWS`).
  - Remaining: the Bubbles and Tree views, the period history, Regular
    investments (`REGULAR-INVEST`), the total gain parts, the rows to X43e/f/
    g/h/j, the holding rows to X44 and the class badge.
- Status (2026-11-29, third step): the demo portfolio fixture is built.
  - `lib/app/demo/investment_sample.dart` seeds the Appendix A holdings,
    trades, quotes and FX in the demo vault. X43 in the demo now shows
    $129,800, +$550, 12 holdings and the currency split. The sold VXUS holding
    is skipped by the read. Test: `test/app/demo_investments_test.dart` (1).
    DECISIONS `P4-DEMO-PORTFOLIO`.
  - Remaining: the cost basis (Unrealised, Realised), the Bubbles and Tree
    views, the period history, Regular investments and the total gain parts.
- Status (2026-11-29, fourth step): the cost basis is built.
  - `lib/domain/investments/invested.dart`: invested and realised in the main
    currency at the purchase-date rates, average-cost removal on a sale, a
    fixed realised gain, Missing on a missing rate. Tests:
    `test/domain/investments/invested_test.dart` (10).
  - `PortfolioRepository` reads the FX history for each foreign holding;
    `preparePortfolio` fills Unrealised, its percent and Realised this year.
    The gateway tests cover the arithmetic (11).
  - X43 shows "+$31,600 · 32.2% on cost" and "+$2,140 · in 2026"; the demo
    matches Appendix A. DECISIONS `P4-COST-BASIS`.
  - Remaining: the Tree view (`TREE-TARGETS`), the period history, Regular
    investments, the total gain parts, the rows to X43e/f/g/h/j, the holding
    rows to X44 and the class badge.
- Status (2026-11-29, fifth step): the Bubbles view is built.
  - `lib/design/charts/bubble_pack.dart`: area = value, `data.heat` fill by
    the gain today, a 1 pt inner edge, labels only where they fit, one spoken
    label. Added to the charts gallery with an empty state and four goldens.
  - X43's holdings card has Bubbles (default) and List chips, the key and the
    spoken label; hidden mode shows the List only. Tests: the X43 screen (10)
    and the demo. DECISIONS `X43-VIEWS` updated, `X43-BUBBLE-CENTRE` opened.
  - Remaining: the period history, the total gain parts and the rows to
    X43e/f/g/h/j.
- Status (2026-11-29, seventh step): the Regular investments card is built.
  - `regularInvestmentsFor` reads the investment schedules and their next
    date; X43 shows the name, next date and amount after the currency card.
    The demo seeds "VTI $500 on the 25th". Tests: the gateway (1) and the
    screen (1). DECISIONS `REGULAR-INVEST` closes.
  - Remaining: the period history, the total gain parts and the rows to
    X43e/f/g/h/j.
- Status (2026-11-29, sixth step): the Tree view is built.
  - `lib/design/charts/treemap.dart`: the squarified layout, area = value,
    the `data.heat` fill, labels only where they fit and one spoken label.
    Five layout tests. Added to the charts gallery with an empty state and
    four goldens.
  - X43's holdings card has Bubbles, List and Tree. `TREE-TARGETS` closes:
    tiles are not targets; the List is the accessible path. DECISIONS
    `TREE-TARGETS`, `X43-VIEWS`.
  - Remaining: the period history, Regular investments, the total gain parts
    and the rows to X43e/f/g/h/j.
- Status (2026-11-29, eighth step): the hero follows the owner's reference.
  - The kicker, the number with the change at its right, the 1D session line
    with its first and last times, the chips, the caption and the three facts
    in one row (`FactStrip`). No "Show as table" row (`CHART-NO-TABLE`).
  - `AreaLineChart` gains variant `hero` and `ChartTone.heroBackground`; the
    demo seeds the session (9:30 AM to 4:00 PM, $129,800.26 at the close). The
    release path passes no series and shows no line. DECISIONS `X43-HERO`.
  - The line and its end dot use the Wealth accent (`ChartMark.section`), the
    same gold as the chips. DECISIONS `X43-HERO`, `X43-HERO-LINE`.
  - Tests: the screen (14), the demo (1), the chart variant (1), and four
    X43 goldens plus four hidden goldens, all checked.
- Status (2026-11-30, ninth step): the HoldingsCard controls and groups.
  - The card header has the group menu (Holdings · Sectors · Markets), three
    icon-only view controls (Bubbles · List · Tree) and a filter control with
    a dot when a choice is not default. `IconSegmentedControl`,
    `MenuTitleButton`, `FilterSheet` and the `AppIconButton` dot are new
    design components.
  - `portfolioHoldingGroups` groups by holding, sector or market, filters by
    account and asset type, sorts by value or gain percent, orders, counts and
    gives shares by largest remainder. The count applies before the shares.
  - Schema version 12 adds `securities.sector`; the demo seeds five stocks.
    A fund, ETF, bond, gold or cash row shows "Not recorded" in the sector
    view. DECISIONS `SECURITY-SECTOR`.
  - `BubblePack` now places the largest bubble at the centre and packs the
    rest around it; labels show the symbol, change percent and share where
    they fit. DECISIONS `X43-BUBBLE-CENTRE` closes.
  - Sold in [year] and the Gain and Invested sorts stay disabled until the
    read carries per-sale and per-holding cost data. DECISIONS
    `X43-HOLDINGS-CARD`, `X43-VIEWS`.
  - Tests: grouping (11), migration 12 (3), the screen (17), the demo (1);
    X43 and chart goldens at 1.0 and 2.0, dark and Light, plus hidden.
  - The value-history domain is built (`X43-PERIOD-HISTORY`):
    `lib/domain/investments/value_history.dart` values the portfolio at any
    past date from the transactions, the dated price, the dated rate and the
    cash read (8 tests). The prepared read supplies those facts
    (`lib/app/portfolio_history.dart`, 4 tests) and `PortfolioRepository`
    gains `quotesFor` and `externalFlows`. The gateway records 12 month ends
    plus today, and `PortfolioView.changeFor` answers 1M, 1Y and All with the
    change less money put in and the TWR percent (3 tests). X43g now reads the
    same history: one request per period, a point on every flow date, and All
    opening at the first recorded value (5 tests). The period hero line is
    drawn from the history (2 tests, four goldens). Remaining: the Sold read,
    per-holding invested and the total gain parts.

### P4-14 — Holding detail (X44)

- Objective: one holding with its price history, position facts, lots and
  sources.
- Refs: SCREENS X44; SPEC 6.7, 9.4.
- Depends on: P4-13. Blocks P4-23.
- Owner: Feature builder.
- Contract: price chart with end dot, average-cost line and lots at their
  price; spent, unrealised, dividends, shares of investments and net worth,
  realised; where the shares came from; lots with dates and gains; next vest
  and sector. A missing price makes the value Missing.
- Acceptance: F11-A; lot gains sum to the unrealised gain; goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance.
- Status (2026-12-01): built.
  - `lib/domain/investments/holding_detail.dart`: the acquisition lots, the
    origin shares with whole percents, and the period price series (last quote
    of each month, at most 12 points; 1D uses the two latest quotes). A period
    with fewer than two prices has no line. Tests:
    `test/domain/investments/holding_detail_test.dart` (16).
  - `InvestmentTransactionType` gains `esppPurchase` as an acquisition, so the
    "Purchase plan" origin exists. Tests:
    `test/domain/investments/espp_purchase_test.dart` (3).
  - `prepareHoldingDetail` and `SqlHoldingDetailGateway` in
    `lib/app/portfolio_gateway.dart` prepare the value, today's change,
    invested, unrealised, realised, dividends, the two shares, the average
    cost and the lots. Tests:
    `test/features/investments/holding_detail_gateway_test.dart` (6), including
    the Appendix A $31,200.26.
  - `X44Holding` (`lib/features/investments/x44_holding.dart`) shows the hero,
    the 1D/1W/1M/YTD/1Y/All chips, the price line with the dashed average-cost
    reference and lot dots, Position, Where the shares came from, Lots and the
    holding facts. The X43 holding rows open it (`/x44`). Tests:
    `test/features/investments/x44_holding_test.dart` (6) plus four goldens.
  - `AreaLineChart` gains the optional dashed reference and marks (DESIGN 7.2).
  - DECISIONS `X44-LOTS-BASIS`, `X44-CHART-REFERENCE`, `X44-PERIODS`,
    `X44-SCREEN-GAPS`.
- Remaining: the price table is not built (`CHART-NO-TABLE`); the origins are a
  list, not a share bar (`X44-ORIGINS-BAR`); Next vest needs a holding-to-grant
  link (`X44-NEXT-VEST`); a per-lot gain needs an authored lot allocation.

### P4-15 — Allocation (X43b, X43c, X43d)

- Objective: one grouping screen for class, market, sector and currency.
- Refs: SCREENS X43b–X43d; SPEC 6.7.
- Depends on: P4-13. Blocks P4-23.
- Owner: Feature builder.
- Contract: group chips; ring chart with largest first and whole-percent
  shares that add to 100; groups with value, share and holdings; a caption
  per grouping; sector look-through toggle off by default; target mix "Not
  set" until v1.1.
- Acceptance: shares use `Percent.split`; the ring and the key agree; a
  missing value makes the group Missing; goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance + design.
- Status (2026-12-01): built.
  - `lib/domain/investments/allocation.dart`: one grouping function for class,
    market, sector and currency, largest first, whole percents from
    `Percent.split`, and one Missing value makes the total and every share
    Missing. Tests: `test/domain/investments/allocation_test.dart` (7).
  - `lib/features/investments/x43b_allocation.dart` (`/x43b`): the Group by
    chips, the hero, the ring, the group rows, the sector switch, the caption
    and the Target mix row. `allocationFor` maps the prepared investments view
    (`test/features/investments/allocation_models_test.dart`, 3). The X43
    "Allocation" row opens it.
  - `RingChart` (`lib/design/charts/ring_chart.dart`) and the allocation marks
    in `ChartMark` (DECISIONS `ALLOCATION-MARKS`, `X43B-CHART`). The charts
    gallery gains a data and an empty ring; the charts goldens are updated.
  - Tests: `test/features/investments/x43b_allocation_test.dart` (7) plus four
    goldens.
  - DECISIONS `ALLOCATION-MARKS`, `X43B-GROUPS`, `X43B-CHART`,
    `X43B-TARGET`.
- Remaining: the ring table (`CHART-NO-TABLE`); the fund look-through waits
  for imported fund holdings (`X43D-LOOK-THROUGH`); the target mix is v1.1.

### P4-16 — Gains, dividends, insights and glossary (X43e, X43f, X43h, X43j)

- Objective: the four read-only analysis screens.
- Refs: SCREENS X43e, X43f, X43h, X43j; SPEC 6.7, 4.5, 4.7.
- Depends on: P4-13. Blocks P4-23.
- Owner: Feature builder.
- Contract: gains split into unrealised by holding and sales in the period;
  dividends received and expected with the calendar (solid received, dashed
  expected, Est.); insights limited to facts from recorded data; the glossary
  opens on its term and returns to the caller with the same period. No
  advice words, no benchmark claim.
- Acceptance: dividend totals equal the recorded and expected rows; the
  glossary labels match SPEC 4.5; goldens.
- Evidence: widget tests, goldens. Reviewer: product and finance + design.
- Status (2026-12-02, complete): X43e, X43f, X43h and X43j are built
  (DECISIONS `X43E-GAINS`, `X43F-DIVIDENDS`, `X43H-INSIGHTS`,
  `X43J-GLOSSARY`).
  - Domain: `investedInMain` returns one `SaleGain` per sale;
    `investmentFlowTotals` gives dividends and fees for the year and all
    time. Tests: `test/domain/investments/sale_ledger_test.dart` (5).
  - Read: `prepareGains`/`SqlGainsGateway` in `lib/app/portfolio_gateway.dart`
    (`test/features/investments/gains_gateway_test.dart`).
  - X43e (`lib/features/investments/x43e_gains.dart`, `/x43e`): the hero, the
    year and all-time chips, the three facts, the per-holding gain bars, the
    sales and the cost facts. The X43 "Gains and tax" row opens it. Tests:
    `test/features/investments/x43e_gains_test.dart` (7) plus four goldens.
  - X43j (`lib/features/investments/x43j_glossary.dart`): the definition
    sheet, opened from X43e and from the X43g "What these numbers mean" card
    with the open period (one X43e widget test).
  - `GainBars` in the charts gallery; the charts goldens are updated.
  - DECISIONS `X43E-GAINS`, `X43J-GLOSSARY`, `P4-16-SLICE`.
  - X43f (`lib/features/investments/x43f_dividends.dart`, `/x43f`): the hero,
    the eighteen-month calendar, the holdings with the yield on cost and the
    estimate caption. The expected month repeats last year's amount
    (`X43F-DIVIDEND-EXPECTED`). `DividendCalendar` in the charts gallery.
    Tests: `test/domain/investments/dividends_test.dart` (6),
    `test/features/investments/dividends_gateway_test.dart` (3),
    `test/features/investments/x43f_dividends_test.dart` (5) plus four
    goldens. DECISIONS `X43F-DIVIDENDS`.
  - X43h (`lib/features/investments/x43h_insights.dart`, `/x43h`): today's
    movers and the largest holding, the currency split and effect, and the
    costs and history. The currency effect uses the first purchase rate
    (`X43H-CURRENCY-EFFECT`); money added is the regular-investment total
    (`X43H-MONEY-ADDED`). Tests:
    `test/domain/investments/currency_effect_test.dart` (5),
    `test/features/investments/insights_gateway_test.dart` (2),
    `test/features/investments/x43h_insights_test.dart` (5) plus four goldens.
  - DECISIONS `X43H-INSIGHTS`.
- Remaining: a dividend schedule and the tax table (X58) stay v1.1 and v1.2;
  the weighted-average currency effect is a later specification task.

### P4-17 — Returns (X43g)

- Objective: cumulative TWR, annualised TWR, XIRR and the metric
  availability rules.
- Refs: SPEC 4.5, 13.12; SCREENS X43g; flows F11; `G04`, PERF-001.
- Depends on: P4-11, P4-12, P4-13. The `G04` correction is closed
  (`CLOSED-G04`).
- Owner: Domain builder then Feature builder. Files allowed:
  `lib/domain/returns/*`, `lib/features/investments/*`.
- Contract: one period control (1M · 1Y · 3Y · 5Y · All, default 1Y) for
  exactly those dates and currency.
  Under one full year: cumulative TWR and the money-weighted return for the
  period, never labelled XIRR. Annual periods: XIRR per year; annualised TWR
  is the CAGR of the return index. Each metric is available or Missing on
  its own. Multiple XIRR roots or no result gives Not available. The
  benchmark chart stays v1.1.
- Acceptance: F11-B (100 to 121, 730 days, 21% total, 10% annual), F11-C
  (deposits without growth give 0%), F11-D, F11-E, F11-F; results within
  0.01 points of the reference fixture; goldens.
- Evidence: formula unit tests, widget tests, goldens. Reviewer: product and
  finance.
- Domain half built (2026-11-29): `lib/domain/returns/` holds the return
  engine, the XIRR solver and the decimal fraction-power kernel. Tests:
  `test/domain/returns/` (32 unit tests).
- Screen half built (2026-12-01): X43g Returns
  (`lib/features/investments/x43g_returns.dart`) with the period chips, the
  hero and the two-measure table, plus the X43 Returns row. The release view is
  Missing for every period until `X43-PERIOD-HISTORY` records a value history
  (DECISIONS `P4-17-X43G`). Tests: `test/features/investments/returns_models_test.dart`,
  `test/features/investments/x43g_returns_test.dart` and four goldens.

### P4-18 — Home final and its sheets (X10–X14)

- Objective: complete Home with data and add the three sheets.
- Refs: SPEC 6.2, 4.6, 5.5; SCREENS X10–X14; flows F02; DECISIONS
  `P2-SPEND-NEXT-INCOME`, `X10-DUE-BASIS`, `GL-TIMELINE-HEIGHT`.
- Depends on: P4-04, P4-09, P4-13, P4-20. Blocks P4-19, P4-10.
- Owner: Feature builder.
- Contract: the main-number choice; the sheets for main number, available
  breakdown and hidden amounts; the target line and 12-month line; the
  attention card; the shortcut row. Close `P2-SPEND-NEXT-INCOME` and
  `X10-DUE-BASIS` when the next income date exists.
- Acceptance: Home opens in 3–5 seconds for five test users; every section 4
  number matches the fixture; hidden amounts keep chart shape; goldens at
  1.0 and 2.0.
- Evidence: widget tests, user-test note, goldens. Reviewer: design and
  accessibility + product and finance.
- Status (2026-12-02): X11, the first days of a month, is built: in the first
  seven days Home shows the close month first (kept hero, its split, the net
  worth at the close and the close row) and the rest of Home after it. The Home
  read carries the close month's summary only inside that window. Tests: the
  Home read and the screen (1), plus four goldens.
- Status (2026-12-01): X13 main number and its Home hero switch are built
  (DECISIONS `P4-HOME-MAIN-NUMBER`). X14 available breakdown is built
  (`P4-HOME-AVAILABLE`). The needs-action card is built (`P4-HOME-ATTENTION`);
  the shortcut row is the Quick look card. X40b is built without the change
  card (`P4-HOME-ABOUT`); the bridge blocks P4-10. X15 search, the Home search
  row (`P4-HOME-SEARCH`), result navigation and the Spending search entry are
  built (P4-19).

### P4-19 — Search (X15)

- Objective: one local search over payments, merchants, accounts and notes.
- Ref: SCREENS X15; SPEC 6.2, 6.5; flows F02; DECISIONS `P2-SEARCH-ENTRY`.
- Depends on: P4-18. Blocks P4-23.
- Owner: Feature builder.
- Contract: one field and the chips All, Payments, Merchants, Accounts and
  Notes (control row). A merchant result opens Category detail; a payment
  result opens Payment detail. Results come from local records only; the
  screen writes nothing and makes no network call. Close
  `P2-SEARCH-ENTRY` and add the Search control to X30 and X37.
- Acceptance: an empty query shows recent items; a Missing value stays
  Missing; no result is written; goldens.
- Evidence: widget tests, goldens. Reviewer: design and accessibility +
  privacy and security.
- Status (2026-12-02): built.
  - A merchant result carries its most used category (from the payment rows)
    and opens X36; an account result opens X41; a payment result opens X39.
    The payment push now passes the id as the route value, which X39 reads.
  - The merchant read groups every recorded payment by merchant and category,
    so the visit count is the whole history and not only the visible rows.
  - The Search control is on X30 and on X37 (header icon).
  - DECISIONS `P2-SEARCH-ENTRY` is closed. Tests:
    `test/features/search/x15_search_test.dart` (5),
    `test/features/spending/payments_screens_test.dart` (X37 header test),
    the X15 and X37 goldens.

### P4-20 — Cash flow forecast (X50b, X51)

- Objective: the lowest expected balance and the event-day step chart.
- Refs: SPEC 4.8, 4.4; SCREENS X50b, X51; flows F14.
- Depends on: P4-04 (balances) and the occurrence reads. Blocks P4-18,
  P4-21.
- Owner: Feature builder with Domain builder for the forecast.
- Contract: day-by-day balance per paying account from repeating payments,
  statements, EMIs, premiums, repeating investments and taxes due; card
  charges reach cash only through the statement payment; event-day balances
  only; below-zero shown in the same neutral style; no next income means
  "next 30 days". The X51 day sheet keeps the caller month and day.
- Acceptance: F14-A (2,415 due, 19,035 left), F14-B, F14-C, F14-D, F14-E;
  the step chart and the table agree; goldens.
- Evidence: forecast unit tests, widget tests, goldens. Reviewer: product and
  finance.
- Status (2026-11-29): the forecast, the step chart, X50b and the X50 row are
  built.
  - `lib/domain/forecast/cash_forecast.dart` projects one account day by day
    on event days only. A Missing opening balance or amount keeps every later
    balance Missing (F14-C); the lowest balance includes the opening point.
    Tests: `test/domain/forecast/cash_forecast_test.dart` (12).
  - `lib/design/charts/step_chart.dart` (`StepChart`): the step shape, the
    lowest point's end-point mark, a zero line below zero, the hidden state.
    Added to the charts gallery and its four goldens.
  - `SqlCashFlowGateway` (`lib/app/cash_flow_gateway.dart`) picks the first
    cash account, reads its balance and the occurrences to the next income
    (or 30 days), and applies the kinds in DECISIONS `X50B-CASH-KINDS`.
    Tests: `test/features/plan/cash_flow_gateway_test.dart` (7): F14-A figures,
    the card charge on the card, the 30-day horizon, a Missing amount, an
    estimated amount, no cash account and no balance.
  - `X50bCashFlow` (`lib/features/plan/x50b_cash_flow.dart`) shows the hero,
    the step chart, the payments card with its meta and caption, and the three
    states. Tests: `test/features/plan/x50b_cash_flow_test.dart` (5), plus four
    goldens. The X50 calendar gains the cash flow row that opens it (one test,
    four updated goldens).
- Remaining: the X51 before/after balance rows and "Add a payment on [date]"
  need a dated payment draft (F14-E); the day sheet already keeps the caller
  month and day. A dividend schedule needs a decision (`X50B-CASH-KINDS`).

### P4-21 — Monthly close and month summary (X70, X71)

- Objective: the five-step close and the saved summary.
- Refs: SPEC 6.9; SCREENS X70, X71; flows F18; `G10`.
- Depends on: P4-04, P4-18, P4-20. Blocks P4-22.
- Owner: Feature builder with Data builder for the close tables.
- Contract: step n of 5 with Skip; a missing statement is named "missing";
  continue or skip records progress; a month is closed only after "Save and
  finish"; the close saves its revision atomically and then requests a
  snapshot; a snapshot failure keeps the close. Later corrections create a
  traceable revision.
- Acceptance: F18-A to F18-E; close under 10 minutes with test data; a
  skipped step keeps Missing or Est. labels; goldens.
- Evidence: widget tests, repository tests, timing note, goldens. Reviewer:
  product and finance + design.
- Status (2026-12-02): the `G10` gate is closed (`CLOSED-G10`). The five-step
  plan is built (`lib/domain/month_close/month_close.dart`, 9 tests;
  DECISIONS `CLOSE-STEPS`). The coverage read is built:
  `lib/app/close_gateway.dart` (anchors for statements and values, the Inbox
  count, and the open-items step kept open; 6 tests). DECISIONS
  `CLOSE-COVERAGE-SOURCES` closed, `CLOSE-OPEN-ITEMS` open. The close writer
  is built (`lib/data/repositories/month_close.dart`: one immutable revision
  per save, sequence and previous link, totals and value state; 7 tests;
  DECISIONS `CLOSE-REVISIONS`). The summary value is built
  (`lib/features/plan/close_summary.dart`: kept, share, six-month trend, net
  worth change, limit, largest category, fees; 6 tests; DECISIONS
  `CLOSE-SUMMARY`). The summary read is built
  (`lib/app/close_summary_gateway.dart`): the Spending and Wealth ports take
  an optional `asOf`, and every request names the close month's last day or an
  earlier month end (DECISIONS `CLOSE-SUMMARY-READ`, 3 tests). The step progress
  is stored and read (`CLOSE-PROGRESS`; 4 tests): a skipped step survives a
  return, and `saved` comes from a revision. The evidence pins are built
  (`CLOSE-PINS`): `planSaveClose` writes one `close_entity_inputs` row per
  pinned anchor, a pin failure fails the close, and `pinsFor` reads them
  (2 tests).
- Status (2026-12-02): the X70 and X71 screens are built (`CLOSE-SCREENS`).
  X70 lists the five steps with Skip and opens X71 on the save step; X71 shows
  the kept number, the six-month percent columns and the facts, and its "Save
  and finish" writes the progress row and one revision. The Home row opens X70
  while a close is open. Tests: the screens (4) and eight goldens. Closed:
  `X70-HERO-TIME`, `X70-STEP-ACTIONS`, `X71-TREND`.

### P4-22 — Private recovery (X83)

- Objective: the local snapshot list, a new snapshot and restore.
- Refs: SPEC 14; SCREENS X83; flows F20; SYSTEM_DESIGN 12–13; `G11`.
- Status (2026-12-02, first part): the encrypted container is built
  (`lib/data/backup/snapshot_container.dart`): AES-GCM with a 256-bit key, the
  header authenticated as additional data, the size cap, and typed outcomes for
  a wrong key, damage, a cut file and an unknown version. Tests:
  `test/data/snapshot_container_test.dart` (9). The dependency is recorded
  (`DEP-CRYPTOGRAPHY`).
- Status (2026-12-02, second part): the recovery key slot and the writer are
  built (`RECOVERY-KEY`). The key is independent of the database key and
  survives a rekey (2 tests). The writer captures with `VACUUM INTO`, checks
  `PRAGMA integrity_check`, seals, publishes under its label and reopens the
  published file (5 tests). A missing key or a short volume publishes nothing;
  the staging copy is deleted in every path. The list and retention are built
  (`SNAPSHOT-LIST`): the directory is the source of truth, a label comes from
  the authenticated header, eight newest are kept and a delete by label
  removes one (7 tests). Remaining: restore and the X83 screen.
- Status (2026-12-09, complete for the debug path): the restore and the X83
  screen are built. `lib/data/backup/restore.dart` opens and validates a
  sealed snapshot, stages a copy, writes a fresh epoch and network-off
  policy, cancels pending jobs and receipt-less intents, marks a parsing
  import `sourceNeeded`, writes a switch journal, switches the active file,
  restores the previous file on failure and reconciles an interrupted switch
  at startup (10 tests; DECISIONS `X83-RESTORE`).
  `lib/app/recovery_gateway.dart` creates the independent recovery key at
  the first snapshot, lists the eight newest and maps typed failures
  (4 tests). `lib/features/settings/x83_backup.dart` is X83: the last
  snapshot hero, the schedule card, the snapshot list, make and restore with
  the replacement confirmation, and the cannot-do card (6 tests, four
  goldens). The X80 Safety row opens X83. A saved month close requests one
  snapshot and a failed snapshot keeps the close (`CLOSED-G10`). Open:
  `X83-SCHEDULE` (the weekly runner), `X83-RESTORE-PROJECTIONS`, the Android
  and process-kill halves of F20-E, and PF-01. The F20-E fault matrix passes
  on the iOS simulator (6 steps,
  `integration_test/phase4_restore_fault_test.dart`;
  `docs/RESTORE_INTERRUPTION_TEST.md`).
- Depends on: P4-21, `G11`. Blocks P4-23.
- Owner: Data builder + Feature builder.
- Contract: encrypted snapshot in app-private storage, excluded from OS
  backup; up to eight; authenticated encryption with a device-bound key;
  capture a consistent database state; validate before publish; keep the
  last valid snapshot; restore stages a complete generation and switches
  atomically after confirmation; no export, share, merge or cloud path.
- Acceptance: F20-A to F20-F; restored totals match; an interrupted restore
  keeps one valid generation; a failed snapshot keeps the old one; goldens.
- Evidence: repository tests with a damaged and a valid snapshot; interruption
  fixture; goldens. Reviewer: privacy and security + product and finance.

### P4-24 — Manual investment events (C04)

- Objective: record a buy, a sell and a dividend by hand, with one cash link.
- Refs: SPEC 6.7, 9.4, 4.5; SCREENS X43, X44; flows F12 step 4; `C04-SCOPE`;
  `CLOSED-G03`.
- Depends on: P4-11 (the model and the repositories). Blocks P4-23.
- Owner: Feature builder with Data builder for the write command.
- Contract: one form with the Buy, Sell and Dividend switch. Buy and sell take
  quantity and price; a dividend takes amount and withholding tax; fee and tax
  are money and zero or more. A sell above the held quantity blocks Save and
  names the held quantity. Save writes the transaction, one cash posting, the
  ChangeLog and the revisions in one command. A foreign currency uses the dated
  local rate; a missing rate leaves that value Missing. A buy and a sell on one
  date leave the order unknown, so that sale's cost is Missing. No broker
  connection, no execution, no network.
- Acceptance: F12-F passes; buy fees and taxes stay in the cost; a sale's fees
  and tax reduce the proceeds; the realised gain is fixed at the sale; a
  repeated Save returns the first receipt; a missing rate is Missing, never 0;
  goldens at 1.0 and 2.0, light and dark.
- Status (2026-12-02): built.
  - `lib/domain/investments/event_draft.dart` holds the rules and the cash
    amounts (19 tests). `lib/data/repositories/investments.dart` gains
    `planRecordEvent`, one command that writes the event, the cash posting, the
    investment transaction and a new holding (5 vault tests).
  - `lib/app/investment_event_gateway.dart` maps a draft to that write and
    reads the options and the held quantity. `lib/features/investments/
    c04_event_editor.dart` is the form: Purchase · Sale · Dividend, account,
    security, date, the numbers and the factual problem lines. The X43 and X44
    rows open it (`/c04`). Tests: the widget (4), the gateway (3) and four
    goldens.
  - The new-security sheet is built (`c04_new_security_sheet.dart`,
    `C04-NEW-SECURITY`): symbol, name, exchange, currency, type and asset
    class, opened from the Security row when the list is empty and from the
    picker. Tests: the sheet path (2), the write (2) and four goldens.
  - The X44 preset is built (`C04-PRESET`): the view carries the account and
    security ids, and X44 passes them to C04.
- Evidence: domain tests, repository tests with Appendix A data, widget tests,
  goldens. Reviewer: product and finance + privacy and security.

### P4-23 — Phase 4 acceptance

- Objective: run the SPEC 17.1 acceptance and write the report.
- Refs: SPEC 17.1; AGENTS 7; `docs/PHASE3_ACCEPTANCE.md` as the shape.
- Depends on: P4-01 to P4-24. Blocks v1 release planning.
- Owner: Feature builder with all reviewers. Files allowed:
  `docs/PHASE4_ACCEPTANCE.md`, `integration_test/phase4_*.dart`,
  `docs/TASKS_PHASE4.md` (status only), `docs/DECISIONS.md`.
- Contract: every accept item with evidence, or a stated not-met item.
- Acceptance: the 3–5 second Home user test; every section 4 number against
  Appendix A; a recorded buy, sell and dividend match the Appendix A cost
  basis, realised gain and dividend totals; attribution adds up; interest and
  contribution projections; 13.12 TWR and XIRR; a snapshot restore with
  identical totals; an interrupted restore keeps a valid generation; a close
  under 10 minutes; all AGENTS 4 commands pass.
- Evidence: the report with command logs and the device note. Reviewer:
  product and finance + design and accessibility + privacy and security.

- Status (2026-12-09): the report is written (`docs/PHASE4_ACCEPTANCE.md`)
  and `integration_test/phase4_position_test.dart` is added. Phase 4 is not
  accepted. Met: investment events, attribution, interest and contribution
  projections, TWR and XIRR, the restore total comparison, the Section 4
  sweep, and the local commands. The integration suite passes on the iPhone 18
  Pro simulator (iOS 27.0). Not met: the Home user test, the close timing and
  the F20-E interrupted-restore fault injection. Android is not run: no
  Android SDK on this host. P4-22 and the gold and silver form are merged on
  `main`. The Home user test kit is `docs/USABILITY_HOME_TEST.md`; it needs
  five people. The close timing kit is `docs/TIMING_CLOSE_TEST.md`; it needs
  one timed session.
- Status (2026-12-11): the F20-E fault matrix is added
  (`integration_test/phase4_restore_fault_test.dart`, 6 steps) and passes on
  the iPhone 18 Pro simulator (iOS 27.0); the full integration suite runs 8
  tests in 3 files in 1:42. The startup reconcile now also deletes the
  plaintext staged copy and the rollback clears it. The plan and the result
  sheet are in `docs/RESTORE_INTERRUPTION_TEST.md`. The report conclusion is
  corrected to match the table. Android and a process kill on a physical
  device stay open.
- Evidence: the report with command logs and the device note.

## Phase 4 exit criteria

- SPEC 17.1 "Accept when" items pass with evidence, or are named as not met.
- AGENTS 7 definition of done for every task.
- No gate stays open for a shipped feature. `G03`, `G04`, `G09`, `G10` and
  `G11` close in their own documentation pull requests before the code that
  needs them.
- `P2-SEARCH-ENTRY`, `P2-SPEND-NEXT-INCOME`, `X10-DUE-BASIS` and
  `GL-TIMELINE-HEIGHT` close with the tasks that settle them.
- Device gates keep their status. Phase 4 does not close `PF-01`, DB-A,
  DB-B, `T07-CIPHER-BUILD` or the T08/T11 native bindings.

## Not in Phase 4

- Goals (X52, X53) and the net worth target record: v1.1 (`G09`).
- Protect and policies (X55, X56), the emergency sheet (X57): v1.1 and v1.2.
- Tax and year (X58), Tools and calculators (X59, X59b): v1.2.
- The benchmark chart on Returns, allocation by sector inside funds, a
  target mix against current values: v1.1.
- CSV, Excel, OFX, QIF, CAMT.053, MT940, QR, receipt photo, holdings
  screenshot and share intake: deferred Phase 3 items with no route.
- Local capture sources (X81): v1.1. No email connector (X82), ever.
- Any network path, export, sync, analytics or remote processing.
