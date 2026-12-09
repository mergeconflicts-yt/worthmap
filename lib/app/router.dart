// T09 (SPEC 5.1-5.4; DESIGN 3; AGENTS 11): the Phase 1 router.
//
// Rules implemented here:
//   - every route carries its Section (DESIGN 3; SCREENS.md screen table);
//   - a deep link waits behind unlock: when the gate is closed, the router
//     redirects to X02 and preserves the target, so unlocking continues to
//     it without replaying Save/Confirm/Delete (no such mutation route
//     exists; the redirect drops query parameters so a pasted URL can never
//     carry an amount or a command);
//   - no amounts in URLs or logs: every incoming location is reduced to a
//     bare path, and router logs carry event names only (AGENTS 2.6);
//   - an unavailable target returns to the nearest parent (the Home tab
//     root in Phase 1);
//   - a tab re-select returns to the tab root;
//   - the gallery is a debug-only route.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/speech/speech.dart';
import '../design/design.dart';
import '../domain/investments/allocation.dart';
import '../domain/month_close/month_close.dart';
import '../domain/numbers/net_worth_bridge.dart';
import '../features/accounts/account_detail_models.dart';
import '../features/accounts/account_draft.dart';
import '../features/accounts/account_models.dart';
import '../features/accounts/x41_account_detail.dart';
import '../features/accounts/x41c_retirement.dart';
import '../features/accounts/x41e_car.dart';
import '../features/accounts/x41f_deposit.dart';
import '../features/accounts/x42_add_chooser.dart';
import '../features/accounts/x42b_account_editor.dart';
import '../features/accounts/x42b_card_editor.dart';
import '../features/accounts/x42b_deposit_editor.dart';
import '../features/accounts/x42b_loan_editor.dart';
import '../features/accounts/x42b_pension_editor.dart';
import '../features/accounts/x42b_precious_metal_editor.dart';
import '../features/accounts/x42b_vehicle_editor.dart';
import '../features/add/payment_draft.dart';
import '../features/add/payment_models.dart';
import '../features/add/transfer_draft.dart';
import '../features/add/transfer_models.dart';
import '../features/add/voice/x24_voice_capture.dart';
import '../features/add/x20_add_payment.dart';
import '../features/add/x26_transfer.dart';
import '../features/add/x29_add_chooser.dart';
import '../features/history/c06_history.dart';
import '../features/history/history_models.dart';
import '../features/home/home_host.dart';
import '../features/home/home_main_number.dart';
import '../features/home/home_models.dart';
import '../features/home/x03_home_first.dart';
import '../features/home/x13_main_number.dart';
import '../features/home/x14_available.dart';
import '../features/home/x40b_about.dart';
import '../features/import/import_models.dart';
import '../features/import/x63_import.dart';
import '../features/inbox/inbox_models.dart';
import '../features/inbox/x60_inbox.dart';
import '../features/investments/c04_event_editor.dart';
import '../features/investments/c04_event_models.dart';
import '../features/investments/returns_models.dart';
import '../features/investments/x43_investments.dart';
import '../features/investments/x43b_allocation.dart';
import '../features/investments/x43e_gains.dart';
import '../features/investments/x43f_dividends.dart';
import '../features/investments/x43g_returns.dart';
import '../features/investments/x43h_insights.dart';
import '../features/investments/x44_holding.dart';
import '../features/investments/x89_offline_prices.dart';
import '../features/plan/cash_flow_models.dart';
import '../features/plan/plan_models.dart';
import '../features/plan/x41d_cash_bank.dart';
import '../features/plan/x50_plan.dart';
import '../features/plan/x50b_cash_flow.dart';
import '../features/plan/x70_close.dart';
import '../features/plan/x71_summary.dart';
import '../features/search/search_models.dart';
import '../features/search/x15_search.dart';
import '../features/settings/x80_settings.dart';
import '../features/settings/x83_backup.dart';
import '../features/settings/x86_privacy.dart';
import '../features/spending/c02_schedule_editor.dart';
import '../features/spending/c03_rule_editor.dart';
import '../features/spending/payments_models.dart';
import '../features/spending/repeating_models.dart';
import '../features/spending/spending_models.dart';
import '../features/spending/x30_spending.dart';
import '../features/spending/x30c_where_it_goes.dart';
import '../features/spending/x31_money_in.dart';
import '../features/spending/x32_budget.dart';
import '../features/spending/x33_edit_limits.dart';
import '../features/spending/x34_repeating.dart';
import '../features/spending/x35_repeating_detail.dart';
import '../features/spending/x36_category_detail.dart';
import '../features/spending/x37_all_payments.dart';
import '../features/spending/x39_payment_detail.dart';
import '../features/spending/x84_rules.dart';
import '../features/start/x01_welcome.dart';
import '../features/start/x02_lock.dart';
import '../features/wealth/owe_models.dart';
import '../features/wealth/wealth_models.dart';
import '../features/wealth/x40_wealth.dart';
import '../features/wealth/x46_owe.dart';
import '../features/wealth/x47_loan.dart';
import '../features/wealth/x48_card.dart';
import '../features/wealth/x49_shares_from_work.dart';
import '../l10n/generated/app_localizations.dart';
import 'equity_gateway.dart';
import 'import_intake.dart';
import 'payments_gateway.dart';
import 'portfolio_gateway.dart';
import 'recovery_gateway.dart';
import 'section_scope.dart';

/// The Phase 1 route paths. Screen ids per SPEC 5.4 and SCREENS.md.
enum AppRoute {
  welcome('/x01', 'X01'),
  lock('/x02', 'X02'),
  home('/x03', 'X03'),
  addAsset('/x42', 'X42'),
  accountEditor('/x42b', 'X42b'),
  accountDetail('/x41', 'X41'),
  retirementDetail('/x41c', 'X41c'),
  depositDetail('/x41f', 'X41f'),
  carDetail('/x41e', 'X41e'),
  cashFlow('/x50b', 'X50b'),
  cashBank('/x41d', 'X41d'),
  owe('/x46', 'X46'),
  loanDetail('/x47', 'X47'),
  cardDetail('/x48', 'X48'),
  sharesFromWork('/x49', 'X49'),
  paymentAdd('/x20', 'X20'),
  transferAdd('/x26', 'X26'),
  voiceCapture('/x24', 'X24'),
  settings('/x80', 'X80'),
  recovery('/x83', 'X83'),
  inbox('/x60', 'X60'),
  importHub('/x63', 'X63'),
  spending('/x30', 'X30'),
  wealth('/x40', 'X40'),
  investments('/x43', 'X43'),
  allocation('/x43b', 'X43b'),
  gains('/x43e', 'X43e'),
  dividends('/x43f', 'X43f'),
  insights('/x43h', 'X43h'),
  returns('/x43g', 'X43g'),
  holdingDetail('/x44', 'X44'),
  investmentEvent('/c04', 'C04'),
  offlinePrices('/x89', 'X89'),
  plan('/x50', 'X50'),
  monthClose('/x70', 'X70'),
  monthSummary('/x71', 'X71'),
  whereItGoes('/x30c', 'X30c'),
  moneyIn('/x31', 'X31'),
  budget('/x32', 'X32'),
  editLimits('/x33', 'X33'),
  category('/x36', 'X36'),
  allPayments('/x37', 'X37'),
  paymentDetail('/x39', 'X39'),
  repeating('/x34', 'X34'),
  repeatingDetail('/x35', 'X35'),
  rules('/x84', 'X84'),
  scheduleEditor('/c02', 'C02'),
  ruleEditor('/c03', 'C03'),
  history('/c06', 'C06'),
  search('/x15', 'X15'),
  privacy('/x86', 'X86'),
  gallery('/dev/gallery', 'GALLERY');

  const AppRoute(this.path, this.screenId);

  final String path;

  /// The SPEC screen id, used for the semantic label and the logs.
  final String screenId;
}

/// The router-visible gate. T08's `LockController` backs the real
/// implementation; tests inject a scripted gate.
abstract interface class LockGate {
  /// True when an unlocked session may reach private routes.
  bool get admissionOpen;
}

/// A gate that reports open. Placeholder until T10 wires X02 to the
/// LockController (DECISION-PENDING: T09-AUTH-GATE-WIRING). Never used on a
/// path that holds user data in Phase 1: Phase 1 screens carry no records.
final class AlwaysOpenGate implements LockGate {
  const AlwaysOpenGate();

  @override
  bool get admissionOpen => true;
}

/// Safe router log events (no locations, no amounts; AGENTS 2.6).
enum RouterLogEvent {
  deepLinkDeferred,
  deepLinkResumed,
  unknownTargetRouted,
  tabReselect,
  galleryOpened,
}

/// X43b: the group control from the route, Class by default.
AllocationGrouping _allocationGrouping(String? value) => switch (value) {
      'market' => AllocationGrouping.market,
      'sector' => AllocationGrouping.sector,
      'currency' => AllocationGrouping.currency,
      _ => AllocationGrouping.assetClass,
    };

/// Builds the Phase 1 router. [screens] supplies the widget builders so the
/// router stays free of feature imports (T10 fills them).
final class ContourRouter {
  ContourRouter({
    LockGate? gate,
    this.onLog,
    AccountsGateway? accounts,
    DepositGateway? deposits,
    PensionGateway? pensions,
    CardGateway? cards,
    LoanGateway? loans,
    VehicleGateway? vehicles,
    PreciousMetalGateway? preciousMetals,
    AccountDetailGateway? accountDetails,
    AccountDraftStore? accountDrafts,
    PaymentsGateway? payments,
    PaymentDraftStore? paymentDrafts,
    TransferGateway? transfers,
    TransferDraftStore? transferDrafts,
    SpeechPort? speech,
    InboxGateway? inbox,
    SpendingGateway? spending,
    PaymentsReadGateway? paymentsRead,
    RepeatingGateway? repeating,
    HistoryGateway? history,
    HomeGateway? home,
    WealthGateway? wealth,
    PlanGateway? plan,
    CashFlowGateway? cashFlow,
    OweGateway? owe,
    PortfolioGateway? portfolio,
    GainsGateway? gains,
    DividendsGateway? dividends,
    InsightsGateway? insights,
    HoldingDetailGateway? holdingDetail,
    InvestmentEventGateway? events,
    CloseScreenGateway? close,
    ReturnsGateway? returns,
    EquityGateway? equity,
    ImportGateway? imports,
    ImportFileIntake? importFiles,
    ImportPasswordVault? importPasswords,
    SearchGateway? search,
    RecoveryGateway? recovery,
    Future<void> Function()? onRestored,
    Future<NetWorthBridgeResult?> Function()? netWorthBridge,
    String? initialLocation,
    Widget? gallery,
    bool demoEntries = false,
    String mainCurrency = 'USD',
    Future<void> Function(String code)? onStartFromWelcome,
    ValueNotifier<HomeMainNumber>? homeMainNumber,
    Future<void> Function(HomeMainNumber value)? onHomeMainNumberChanged,
  })  : _initialLocation = initialLocation ?? AppRoute.welcome.path,
        _mainCurrency = mainCurrency,
        _onStartFromWelcome = onStartFromWelcome,
        _homeMainNumber =
            homeMainNumber ?? ValueNotifier(defaultHomeMainNumber),
        _onHomeMainNumberChanged = onHomeMainNumberChanged,
        _demoEntries = demoEntries,
        _gallery = gallery,
        _gate = gate ?? const AlwaysOpenGate(),
        _accounts = accounts ?? const UnavailableAccountsGateway(),
        _deposits = deposits ?? const UnavailableDepositGateway(),
        _pensions = pensions ?? const UnavailablePensionGateway(),
        _cards = cards ?? const UnavailableCardGateway(),
        _loans = loans ?? const UnavailableLoanGateway(),
        _vehicles = vehicles ?? const UnavailableVehicleGateway(),
        _preciousMetals =
            preciousMetals ?? const UnavailablePreciousMetalGateway(),
        _accountDetails =
            accountDetails ?? const UnavailableAccountDetailGateway(),
        _accountDrafts = accountDrafts,
        _payments = payments ?? const UnavailablePaymentsGateway(),
        _paymentDrafts = paymentDrafts,
        _transfers = transfers ?? const UnavailableTransferGateway(),
        _transferDrafts = transferDrafts,
        _speech = speech ?? const UnavailableSpeechPort(),
        _inbox = inbox ?? const UnavailableInboxGateway(),
        _spending = spending ?? const UnavailableSpendingGateway(),
        _paymentsRead = paymentsRead ?? const UnavailablePaymentsReadGateway(),
        _repeating = repeating ?? const UnavailableRepeatingGateway(),
        _history = history ?? const UnavailableHistoryGateway(),
        _home = home,
        _wealth = wealth ?? const UnavailableWealthGateway(),
        _plan = plan ?? const UnavailablePlanGateway(),
        _cashFlow = cashFlow ?? const UnavailableCashFlowGateway(),
        _owe = owe ?? const UnavailableOweGateway(),
        _portfolio = portfolio ?? const UnavailablePortfolioGateway(),
        _gains = gains ?? const UnavailableGainsGateway(),
        _dividends = dividends ?? const UnavailableDividendsGateway(),
        _insights = insights ?? const UnavailableInsightsGateway(),
        _holdingDetail =
            holdingDetail ?? const UnavailableHoldingDetailGateway(),
        _events = events ?? const UnavailableEventGateway(),
        _close = close ?? const UnavailableCloseScreenGateway(),
        _returns = returns ?? const UnavailableReturnsGateway(),
        _equity = equity ?? const UnavailableEquityGateway(),
        _imports = imports ?? const UnavailableImportGateway(),
        _importFiles = importFiles ?? const PlatformImportFileIntake(),
        _importPasswords = importPasswords,
        _search = search ?? const UnavailableSearchGateway(),
        _recovery = recovery ?? const UnavailableRecoveryGateway(),
        _onRestored = onRestored,
        _netWorthBridge = netWorthBridge;

  final LockGate _gate;

  /// X15: the local search read.
  final SearchGateway _search;

  /// X83: the local recovery read and writes.
  final RecoveryGateway _recovery;

  /// Runs after a restore switches the active database.
  final Future<void> Function()? _onRestored;

  /// X40b: the net worth bridge for the current month.
  final Future<NetWorthBridgeResult?> Function()? _netWorthBridge;

  /// SCREENS X13: the Home main number. A notifier so X13 changes the hero
  /// without a router rebuild.
  final ValueNotifier<HomeMainNumber> _homeMainNumber;

  /// Writes the main-number choice. Null keeps the change for this session.
  final Future<void> Function(HomeMainNumber value)? _onHomeMainNumberChanged;

  /// The account port for C01. The app composition injects the SQL gateway
  /// when the vault is open; the default is the factual unavailable state.
  final AccountsGateway _accounts;

  /// The deposit port for X42b. The app composition injects the SQL gateway
  /// when the vault is open; the default is the factual unavailable state.
  final DepositGateway _deposits;

  /// The pension port for X42b. The default is the factual unavailable state.
  final PensionGateway _pensions;

  /// The card port for X42b. The default is the factual unavailable state.
  final CardGateway _cards;

  /// The loan port for X42b. The default is the factual unavailable state.
  final LoanGateway _loans;

  /// The X50b port. The default is the unavailable state.
  final CashFlowGateway _cashFlow;

  /// The X46 port. The default is the unavailable state.
  final OweGateway _owe;
  final PortfolioGateway _portfolio;

  /// X43e: the gains read.
  final GainsGateway _gains;

  /// X43f: the dividends read.
  final DividendsGateway _dividends;

  /// X43h: the insights read.
  final InsightsGateway _insights;

  /// X44: the holding detail read.
  final HoldingDetailGateway _holdingDetail;
  final InvestmentEventGateway _events;
  final CloseScreenGateway _close;
  final ReturnsGateway _returns;

  /// The X49 port. The default is the unavailable state.
  final EquityGateway _equity;

  /// The vehicle port for X42b. The default is the unavailable state.
  final VehicleGateway _vehicles;

  /// The gold and silver port for X42b. The default is the unavailable state.
  final PreciousMetalGateway _preciousMetals;

  /// The X41 port. The default is the factual unavailable state.
  final AccountDetailGateway _accountDetails;

  /// The C01 draft store. The app composition injects the P13 adapter; null
  /// keeps the form in memory only.
  final AccountDraftStore? _accountDrafts;

  /// The payment port for X20. The default is the factual unavailable state.
  final PaymentsGateway _payments;

  /// The X20 draft store. Null keeps the form in memory only.
  final PaymentDraftStore? _paymentDrafts;

  /// The transfer port for X26. The default is the factual unavailable state.
  final TransferGateway _transfers;

  /// The X26 draft store. Null keeps the form in memory only.
  final TransferDraftStore? _transferDrafts;

  /// The local speech port for P24. The default states that voice is
  /// unavailable until a native binding passes the SPEC 8.19 record.
  final SpeechPort _speech;

  /// The Inbox port for X60. Without a producer the page is empty.
  final InboxGateway _inbox;

  /// The Spending port for X30–X33. The default states the vault is closed.
  final SpendingGateway _spending;

  /// The payment list, detail and category port for X36–X39.
  final PaymentsReadGateway _paymentsRead;

  /// The repeating and rules port for X34, X35, X84, C02 and C03.
  final RepeatingGateway _repeating;

  /// The activity history port for C06.
  final HistoryGateway _history;

  /// The Home summary port. Null keeps X03, the first-run Home.
  final HomeGateway? _home;

  /// The Wealth read port for X40. The default is the factual unavailable
  /// state until the vault composition mounts the SQL gateway.
  final WealthGateway _wealth;

  /// The Plan read port for X50. The default is the factual unavailable
  /// state until the vault composition mounts the SQL gateway.
  final PlanGateway _plan;

  /// The PDF import port for X63.
  final ImportGateway _imports;

  /// The local PDF intake for X63. The platform binding mounts the system
  /// picker; a platform without it reports the factual unavailable state.
  final ImportFileIntake _importFiles;

  /// The X64 password vault. Null keeps the password in the dialog only.
  final ImportPasswordVault? _importPasswords;

  /// The chosen main currency (SPEC 4.4).
  final String _mainCurrency;

  /// Saves the X01 choice and opens Home. Null keeps the debug jump.
  final Future<void> Function(String code)? _onStartFromWelcome;

  /// The first route. The demo composition starts on the gallery.
  final String _initialLocation;

  /// A debug gallery replacement (the demo menu). Null keeps the placeholder.
  final Widget? _gallery;

  /// Demo composition only: Home offers Spending and Add while the tab shell
  /// is not mounted (P18-SHELL-MOUNT).
  final bool _demoEntries;

  /// Event-name sink for the app's count-only log surface.
  final void Function(RouterLogEvent event)? onLog;

  /// The deferred deep-link target, restored after unlock. Path only; any
  /// query is dropped (no amounts in URLs).
  String? _pendingLocation;

  /// HOME-EMPTY: the first-item Add chooser opens once per app session.
  var _emptyHomePromptShown = false;

  /// The locked route stays available behind a closed gate: X02 itself must
  /// not redirect to itself.
  bool _onLockRoute(GoRouterState state) =>
      state.matchedLocation == AppRoute.lock.path;

  /// Reduces a location to its bare path (drops the query and fragment).
  static String bareLocation(Uri uri) => uri.path;

  GoRouter build() {
    return GoRouter(
      initialLocation: _initialLocation,
      redirect: (context, state) {
        // An unavailable target returns to the nearest parent: the Home tab
        // root in Phase 1 (SPEC 5.4). The check runs before the gate so a
        // pasted junk path cannot lock the app on an unknown screen.
        final path = bareLocation(state.uri);
        final known = AppRoute.values.any((route) => route.path == path);
        if (!known) {
          onLog?.call(RouterLogEvent.unknownTargetRouted);
          return AppRoute.home.path;
        }
        final bare = path;
        if (_onLockRoute(state) || _gate.admissionOpen) {
          if (_pendingLocation != null && _gate.admissionOpen) {
            final target = _pendingLocation;
            _pendingLocation = null;
            onLog?.call(RouterLogEvent.deepLinkResumed);
            return target;
          }
          return null;
        }
        // A deep link behind unlock waits: redirect to X02 and keep the
        // bare target. It never replays a mutation because only the path
        // survives.
        _pendingLocation = bare;
        onLog?.call(RouterLogEvent.deepLinkDeferred);
        return AppRoute.lock.path;
      },
      routes: [
        _route(
          AppRoute.welcome,
          X01Welcome(
            currencyCode: _mainCurrency,
            onStart: _onStartFromWelcome,
          ),
        ),
        _route(AppRoute.lock, const X02Lock()),
        GoRoute(
          path: AppRoute.home.path,
          name: AppRoute.home.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.home,
            _home == null
                ? X03HomeFirstRun(
                    onSpending: _demoEntries
                        ? () => context.push(AppRoute.spending.path)
                        : null,
                    onAddPayment: _demoEntries
                        ? () => context.push(AppRoute.paymentAdd.path)
                        : null,
                    currencyCode: _mainCurrency,
                    // SCREENS X03 step 1 opens X42, so the person can pick a
                    // bank account, a card or an investment.
                    onAddAccount: () => context.push(AppRoute.addAsset.path),
                  )
                : ValueListenableBuilder<HomeMainNumber>(
                    valueListenable: _homeMainNumber,
                    builder: (BuildContext context, HomeMainNumber number, _) =>
                        HomeHost(
                      gateway: _home,
                      mainNumber: number,
                      onInbox: () => context.push(AppRoute.inbox.path),
                      onSettings: () => context.push(AppRoute.settings.path),
                      onSpending: () => context.push(AppRoute.spending.path),
                      onCash: () => selectTab(Section.wealth, context),
                      onCard: (String? id) => unawaited(
                        context.push(
                          id == null
                              ? AppRoute.owe.path
                              : '${AppRoute.cardDetail.path}?card=$id',
                        ),
                      ),
                      onInvestments: () => unawaited(
                        context.push(AppRoute.investments.path),
                      ),
                      onSubscriptions: () => unawaited(
                        context.push(AppRoute.repeating.path),
                      ),
                      // DECISIONS HOME-EMPTY: an empty Home offers the Add
                      // chooser once per app session, then reloads.
                      onFirstEmpty: () => _promptFirstItem(context),
                      onAvailable: () => _openAvailable(context),
                      onAbout: () => _openAbout(context),
                      onSearch: () => context.push(AppRoute.search.path),
                      onClose: () => context.push(AppRoute.monthClose.path),
                    ),
                  ),
          ),
        ),
        GoRoute(
          path: AppRoute.addAsset.path,
          name: AppRoute.addAsset.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.addAsset,
            X42AddChooser(
              gateway: _accounts,
              onClose: () => _closeOrHome(context),
              // The chosen form returns its account to the caller, so the
              // chooser closes with it (SCREENS X42).
              onPick: (AccountKind kind) async {
                final saved = await context.push<AccountSummary>(
                  '${AppRoute.accountEditor.path}?kind=${kind.name}',
                );
                if (saved != null && context.mounted) {
                  context.pop(saved);
                }
              },
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.accountEditor.path,
          name: AppRoute.accountEditor.screenId,
          builder: (context, state) {
            final kind = _accountKind(state.uri.queryParameters['kind']);
            if (kind == AccountKind.deposit) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bDepositEditor(
                  gateway: _deposits,
                  currencyCode: _mainCurrency,
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            if (kind == AccountKind.pension) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bPensionEditor(
                  gateway: _pensions,
                  currencyCode: _mainCurrency,
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            if (kind == AccountKind.card) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bCardEditor(
                  gateway: _cards,
                  accounts: _accounts,
                  currencyCode: _mainCurrency,
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            if (kind == AccountKind.loan) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bLoanEditor(
                  gateway: _loans,
                  accounts: _accounts,
                  currencyCode: _mainCurrency,
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            if (kind == AccountKind.vehicle) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bVehicleEditor(
                  gateway: _vehicles,
                  currencyCode: _mainCurrency,
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            if (kind == AccountKind.preciousMetal) {
              return _screenScaffold(
                AppRoute.accountEditor,
                X42bPreciousMetalEditor(
                  gateway: _preciousMetals,
                  currencyCode: _mainCurrency,
                  today: paymentToday(),
                  onClose: () => _closeOrHome(context),
                  onSaved: (AccountSummary account) => context.pop(account),
                ),
              );
            }
            return _screenScaffold(
              AppRoute.accountEditor,
              X42bAccountEditor(
                gateway: _accounts,
                drafts: _accountDrafts,
                currencyCode: _mainCurrency,
                kind: kind,
                onClose: () => _closeOrHome(context),
                onSaved: (AccountSummary account) => context.pop(account),
              ),
            );
          },
        ),
        GoRoute(
          path: AppRoute.accountDetail.path,
          name: AppRoute.accountDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.accountDetail,
            X41AccountDetail(
              gateway: _accountDetails,
              accountId: state.uri.queryParameters['account'] ?? '',
              onBack: () => _closeOrHome(context),
              onOpenPayment: (String id) => context.push<DeletedPayment>(
                AppRoute.paymentDetail.path,
                extra: id,
              ),
              onOpenAllPayments: () => context.push(AppRoute.allPayments.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.retirementDetail.path,
          name: AppRoute.retirementDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.retirementDetail,
            X41cRetirement(
              gateway: _accountDetails,
              accountId: state.uri.queryParameters['account'] ?? '',
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.depositDetail.path,
          name: AppRoute.depositDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.depositDetail,
            X41fDeposit(
              gateway: _accountDetails,
              accountId: state.uri.queryParameters['account'] ?? '',
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.carDetail.path,
          name: AppRoute.carDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.carDetail,
            X41eCar(
              gateway: _accountDetails,
              accountId: state.uri.queryParameters['account'] ?? '',
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.paymentAdd.path,
          name: AppRoute.paymentAdd.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.paymentAdd,
            X20AddPayment(
              gateway: _payments,
              drafts: _paymentDrafts,
              today: paymentToday(),
              initialKind: state.extra is PaymentKind
                  ? state.extra! as PaymentKind
                  : PaymentKind.expense,
              onClose: () => _closeOrHome(context),
              onSaved: (SavedPayment saved) => context.pop(saved),
              onAddAccount: () => context.push<AccountSummary>(
                AppRoute.accountEditor.path,
              ),
              onTransfer: () async {
                final saved = await context.push<SavedTransfer>(
                  AppRoute.transferAdd.path,
                );
                if (saved != null && context.mounted) {
                  _closeOrHome(context);
                }
              },
              onSpeak: () async {
                final result = await context.push<Object?>(
                  AppRoute.voiceCapture.path,
                );
                if (result is SavedPayment) {
                  if (context.mounted) {
                    _closeOrHome(context);
                  }
                  return null;
                }
                return result is String ? result : null;
              },
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.transferAdd.path,
          name: AppRoute.transferAdd.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.transferAdd,
            X26Transfer(
              gateway: _transfers,
              drafts: _transferDrafts,
              today: paymentToday(),
              onClose: () => _closeOrHome(context),
              onSaved: (SavedTransfer saved) => context.pop(saved),
              onSwitchType: (PaymentKind kind) => context.go(
                AppRoute.paymentAdd.path,
                extra: kind,
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.spending.path,
          name: AppRoute.spending.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.spending,
            X30Spending(
              gateway: _spending,
              onWhereItGoes: () => context.push(AppRoute.whereItGoes.path),
              onAllPayments: () => context.push(AppRoute.allPayments.path),
              onRepeating: () => context.push(AppRoute.repeating.path),
              onMoneyIn: () => context.push(AppRoute.moneyIn.path),
              onBudget: () => context.push(AppRoute.budget.path),
              onEditLimits: () => context.push(AppRoute.editLimits.path),
              onSearch: () => context.push(AppRoute.search.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.wealth.path,
          name: AppRoute.wealth.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.wealth,
            X40Wealth(
              gateway: _wealth,
              onInbox: () => context.push(AppRoute.inbox.path),
              onSettings: () => context.push(AppRoute.settings.path),
              onOpenAccount: (String id) => context.push(
                '${AppRoute.accountDetail.path}?account=$id',
              ),
              onOpenLoan: (String id) =>
                  context.push('${AppRoute.loanDetail.path}?loan=$id'),
              onOpenCard: (String id) =>
                  context.push('${AppRoute.cardDetail.path}?card=$id'),
              onAdd: () => context.push(AppRoute.addAsset.path),
              onOpenOwe: () => context.push(AppRoute.owe.path),
              onOpenInvestments: () => context.push(AppRoute.investments.path),
              onOpenEquity: () => context.push(AppRoute.sharesFromWork.path),
              onAbout: () => _openAbout(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.investments.path,
          name: AppRoute.investments.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.investments,
            X43Investments(
              gateway: _portfolio,
              onBack: () => _closeOrHome(context),
              onReturns: () => context.push(AppRoute.returns.path),
              onOpenPrices: () => context.push(AppRoute.offlinePrices.path),
              onOpenHolding: (String id) => context.push(
                '${AppRoute.holdingDetail.path}?holding=$id',
              ),
              onOpenAllocation: () => context.push(
                '${AppRoute.allocation.path}?group=class',
              ),
              onOpenGains: () => context.push(AppRoute.gains.path),
              onOpenDividends: () => context.push(AppRoute.dividends.path),
              onOpenInsights: () => context.push(AppRoute.insights.path),
              onAddEvent: () => context.push(AppRoute.investmentEvent.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.holdingDetail.path,
          name: AppRoute.holdingDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.holdingDetail,
            X44Holding(
              gateway: _holdingDetail,
              holdingId: state.uri.queryParameters['holding'] ?? '',
              onBack: () => _closeOrHome(context),
              onAddEvent: (String accountId, String securityId) => context.push(
                '${AppRoute.investmentEvent.path}'
                '?account=$accountId&security=$securityId',
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.investmentEvent.path,
          name: AppRoute.investmentEvent.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.investmentEvent,
            C04EventEditor(
              gateway: _events,
              onClose: () => _closeOrHome(context),
              onSaved: () => _closeOrHome(context),
              accountId: state.uri.queryParameters['account'],
              securityId: state.uri.queryParameters['security'],
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.allocation.path,
          name: AppRoute.allocation.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.allocation,
            X43bAllocation(
              gateway: _portfolio,
              grouping: _allocationGrouping(
                state.uri.queryParameters['group'],
              ),
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.insights.path,
          name: AppRoute.insights.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.insights,
            X43hInsights(
              gateway: _insights,
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.dividends.path,
          name: AppRoute.dividends.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.dividends,
            X43fDividends(
              gateway: _dividends,
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.gains.path,
          name: AppRoute.gains.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.gains,
            X43eGains(
              gateway: _gains,
              onBack: () => _closeOrHome(context),
              onReturns: () => context.push(AppRoute.returns.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.returns.path,
          name: AppRoute.returns.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.returns,
            X43gReturns(
              gateway: _returns,
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.offlinePrices.path,
          name: AppRoute.offlinePrices.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.offlinePrices,
            X89OfflinePrices(
              gateway: _portfolio,
              today: paymentToday(),
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.plan.path,
          name: AppRoute.plan.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.plan,
            X50Plan(
              gateway: _plan,
              cashFlow: _cashFlow,
              onOpenCashFlow: () => context.push(AppRoute.cashFlow.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.monthClose.path,
          name: AppRoute.monthClose.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.monthClose,
            X70Close(
              gateway: _close,
              onClose: () => _closeOrHome(context),
              onSaved: () => context.push(AppRoute.monthSummary.path),
              onOpenStep: (CloseStepKind kind) {
                switch (kind) {
                  case CloseStepKind.statements:
                    context.push(AppRoute.importHub.path);
                  case CloseStepKind.inbox:
                    context.push(AppRoute.inbox.path);
                  case CloseStepKind.valueUpdates:
                    context.push(AppRoute.wealth.path);
                  case CloseStepKind.openItems:
                    break;
                  case CloseStepKind.save:
                    context.push(AppRoute.monthSummary.path);
                }
              },
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.monthSummary.path,
          name: AppRoute.monthSummary.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.monthSummary,
            X71Summary(
              gateway: _close,
              onClose: () => context.go(AppRoute.home.path),
              onSaved: () => context.go(AppRoute.home.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.cashFlow.path,
          name: AppRoute.cashFlow.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.cashFlow,
            X50bCashFlow(
              gateway: _cashFlow,
              accountId: state.uri.queryParameters['account'],
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.cashBank.path,
          name: AppRoute.cashBank.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.cashBank,
            X41dCashBank(
              gateway: _cashFlow,
              onBack: () => _closeOrHome(context),
              onOpenCashFlow: (String accountId) => context.push(
                '${AppRoute.cashFlow.path}?account=$accountId',
              ),
              onOpenCalendar: () => context.go(AppRoute.plan.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.owe.path,
          name: AppRoute.owe.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.owe,
            X46Owe(
              gateway: _owe,
              onBack: () => _closeOrHome(context),
              onAdd: () => context.push(AppRoute.addAsset.path),
              onOpenLoan: (String id) =>
                  context.push('${AppRoute.loanDetail.path}?loan=$id'),
              onOpenCard: (String id) =>
                  context.push('${AppRoute.cardDetail.path}?card=$id'),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.loanDetail.path,
          name: AppRoute.loanDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.loanDetail,
            X47Loan(
              gateway: _owe,
              loanId: state.uri.queryParameters['loan'] ?? '',
              today: paymentToday(),
              onBack: () => _closeOrHome(context),
              onOpenAccount: (String id) => context.push(
                '${AppRoute.accountDetail.path}?account=$id',
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.cardDetail.path,
          name: AppRoute.cardDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.cardDetail,
            X48Card(
              gateway: _owe,
              cardId: state.uri.queryParameters['card'] ?? '',
              today: paymentToday(),
              onBack: () => _closeOrHome(context),
              onOpenAccount: (String id) => context.push(
                '${AppRoute.accountDetail.path}?account=$id',
              ),
              onOpenAllPayments: () => context.push(AppRoute.allPayments.path),
              onPayCard: () => context.push(AppRoute.transferAdd.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.sharesFromWork.path,
          name: AppRoute.sharesFromWork.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.sharesFromWork,
            X49SharesFromWork(
              gateway: _equity,
              onBack: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.whereItGoes.path,
          name: AppRoute.whereItGoes.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.whereItGoes,
            X30cWhereItGoes(
              gateway: _spending,
              onClose: () => _closeOrHome(context),
              onCategory: (String id) => context.push(
                AppRoute.category.path,
                extra: id,
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.moneyIn.path,
          name: AppRoute.moneyIn.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.moneyIn,
            X31MoneyIn(
              gateway: _spending,
              onClose: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.budget.path,
          name: AppRoute.budget.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.budget,
            X32Budget(
              gateway: _spending,
              onClose: () => _closeOrHome(context),
              onEditLimits: () => context.push(AppRoute.editLimits.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.editLimits.path,
          name: AppRoute.editLimits.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.editLimits,
            X33EditLimits(
              gateway: _spending,
              onClose: () => _closeOrHome(context),
              onSaved: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.category.path,
          name: AppRoute.category.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.category,
            X36CategoryDetail(
              gateway: _paymentsRead,
              categoryId: state.extra is String ? state.extra! as String : '',
              onClose: () => _closeOrHome(context),
              onOpenPayment: (String id) => context.push<DeletedPayment>(
                AppRoute.paymentDetail.path,
                extra: id,
              ),
              onAllPayments: (String categoryId) => context.push(
                AppRoute.allPayments.path,
                extra: PaymentFilter(
                  period: PaymentPeriod.thisMonth,
                  show: PaymentShowFilter.moneyOut,
                  categoryId: categoryId,
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.allPayments.path,
          name: AppRoute.allPayments.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.allPayments,
            X37AllPayments(
              gateway: _paymentsRead,
              initialFilter: state.extra is PaymentFilter
                  ? state.extra! as PaymentFilter
                  : null,
              onClose: () => _closeOrHome(context),
              onSearch: () => context.push(AppRoute.search.path),
              onOpenPayment: (String id) => context.push<DeletedPayment>(
                AppRoute.paymentDetail.path,
                extra: id,
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.paymentDetail.path,
          name: AppRoute.paymentDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.paymentDetail,
            X39PaymentDetail(
              gateway: _paymentsRead,
              paymentId: state.extra is String ? state.extra! as String : '',
              onClose: () => _closeOrHome(context),
              onDeleted: (DeletedPayment deleted) => context.pop(deleted),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.repeating.path,
          name: AppRoute.repeating.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.repeating,
            X34Repeating(
              gateway: _repeating,
              onClose: () => _closeOrHome(context),
              onAdd: () => context.push(AppRoute.scheduleEditor.path),
              onOpenSchedule: (String id) => context.push(
                AppRoute.repeatingDetail.path,
                extra: id,
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.repeatingDetail.path,
          name: AppRoute.repeatingDetail.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.repeatingDetail,
            X35RepeatingDetail(
              gateway: _repeating,
              scheduleId: state.extra is String ? state.extra! as String : '',
              onClose: () => _closeOrHome(context),
              onAdd: () => context.push(AppRoute.scheduleEditor.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.rules.path,
          name: AppRoute.rules.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.rules,
            X84Rules(
              gateway: _repeating,
              onClose: () => _closeOrHome(context),
              onAddRule: () => context.push(AppRoute.ruleEditor.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.scheduleEditor.path,
          name: AppRoute.scheduleEditor.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.scheduleEditor,
            C02ScheduleEditor(
              gateway: _repeating,
              onClose: () => _closeOrHome(context),
              onSaved: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.ruleEditor.path,
          name: AppRoute.ruleEditor.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.ruleEditor,
            C03RuleEditor(
              gateway: _repeating,
              onClose: () => _closeOrHome(context),
              onSaved: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.history.path,
          name: AppRoute.history.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.history,
            C06History(
              gateway: _history,
              onClose: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.inbox.path,
          name: AppRoute.inbox.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.inbox,
            X60Inbox(
              gateway: _inbox,
              onClose: () => _closeOrHome(context),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.importHub.path,
          name: AppRoute.importHub.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.importHub,
            X63Import(
              gateway: _imports,
              intake: _importFiles,
              accounts: _accounts,
              onClose: () => _closeOrHome(context),
              onOpenInbox: () => context.push(AppRoute.inbox.path),
              passwords: _importPasswords,
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.voiceCapture.path,
          name: AppRoute.voiceCapture.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.voiceCapture,
            X24VoiceCapture(
              gateway: _payments,
              speech: _speech,
              drafts: _paymentDrafts,
              today: paymentToday(),
              onClose: () => _closeOrHome(context),
              onSaved: (SavedPayment saved) => context.pop(saved),
              onContinueWithForm: (String transcript) =>
                  context.pop(transcript),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.search.path,
          name: AppRoute.search.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.search,
            X15Search(
              gateway: _search,
              onBack: () => _closeOrHome(context),
              onOpenPayment: (String id) => context.push(
                AppRoute.paymentDetail.path,
                extra: id,
              ),
              onOpenMerchant: (String id) => context.push(
                AppRoute.category.path,
                extra: id,
              ),
              onOpenAccount: (String id) => context.push(
                '${AppRoute.accountDetail.path}?account=$id',
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.settings.path,
          name: AppRoute.settings.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.settings,
            X80Settings(
              onClose: () => _closeOrHome(context),
              currencyCode: _mainCurrency,
              onMainNumber: () => _openMainNumber(context),
              onRecovery: () => context.push(AppRoute.recovery.path),
            ),
          ),
        ),
        GoRoute(
          path: AppRoute.recovery.path,
          name: AppRoute.recovery.screenId,
          builder: (context, state) => _screenScaffold(
            AppRoute.recovery,
            X83Backup(
              gateway: _recovery,
              onBack: () => _closeOrHome(context),
              onRestored: _onRestored,
            ),
          ),
        ),
        _route(AppRoute.privacy, const X86Privacy()),
        if (kDebugMode)
          GoRoute(
            path: AppRoute.gallery.path,
            name: AppRoute.gallery.screenId,
            builder: (context, state) => _screenScaffold(
              AppRoute.gallery,
              _screenScaffold(
                AppRoute.gallery,
                _gallery ?? const _PlaceholderScreen(),
              ),
            ),
          ),
      ],
    );
  }

  GoRoute _route(AppRoute route, Widget screen) {
    return GoRoute(
      path: route.path,
      name: route.screenId,
      builder: (context, state) => _screenScaffold(route, screen),
    );
  }

  /// Back from a detail screen. It returns to the previous page; a screen
  /// opened directly (a deep link, the demo route or the gallery) has no
  /// previous page, so it opens the Home root instead of failing a pop.
  void _closeOrHome(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoute.home.path);
    }
  }

  /// Wraps the screen in the route's SectionScope (DESIGN 3). A tab root also
  /// carries the floating tab bar (SPEC 5.1).
  Widget _screenScaffold(AppRoute route, Widget screen) {
    if (route == AppRoute.gallery) {
      onLog?.call(RouterLogEvent.galleryOpened);
    }
    final section = sectionForRoute(route);
    return SectionScope(
      section: section,
      child: _isTabRoot(route)
          ? Builder(
              builder: (context) => TabShell(
                tabBar: _tabBar(context, section),
                child: screen,
              ),
            )
          : screen,
    );
  }

  /// Home, Spending, Wealth and Plan are tab roots; their detail screens are
  /// not (SPEC 5.1).
  static bool _isTabRoot(AppRoute route) =>
      route == AppRoute.home ||
      route == AppRoute.spending ||
      route == AppRoute.wealth ||
      route == AppRoute.plan;

  /// SPEC 5.1: Home, Spending, Add, Wealth, Plan. The Add opens the expense
  /// form on every tab until the chooser ships (X29).
  AppTabBar _tabBar(BuildContext context, Section selected) {
    final l = AppLocalizations.of(context);
    return AppTabBar(
      items: <AppTabItem>[
        AppTabItem(
          section: Section.home,
          label: l.tabHome,
          semanticLabel: l.tabHome,
          icon: AppIcons.house,
        ),
        AppTabItem(
          section: Section.spending,
          label: l.tabSpending,
          semanticLabel: l.tabSpending,
          icon: AppIcons.chart,
        ),
        AppTabItem(
          section: Section.wealth,
          label: l.tabWealth,
          semanticLabel: l.tabWealth,
          icon: AppIcons.bank,
        ),
        AppTabItem(
          section: Section.plan,
          label: l.tabPlan,
          semanticLabel: l.tabPlan,
          icon: AppIcons.calendar,
        ),
      ],
      selected: selected,
      onSelect: (section) => selectTab(section, context),
      onAdd: () => _openAdd(context, selected),
      addSemanticLabel: l.tabAdd,
    );
  }

  /// SPEC 5.3, changed by DECISIONS ADD-CHOOSER-ALL: every tab root opens the
  /// X29 chooser, so Income and Transfer are visible beside Expense.
  Future<void> _openAdd(BuildContext context, Section section) async {
    final l = AppLocalizations.of(context);
    final label = switch (section) {
      Section.home => l.tabHome,
      Section.spending || Section.income => l.tabSpending,
      Section.wealth => l.tabWealth,
      Section.plan => l.tabPlan,
    };
    final choice = await showAddChooser(
      context,
      sectionLabel: label,
      // SPEC 5.3: on Plan > Calendar the repeating payment is the first
      // choice.
      first: section == Section.plan ? AddChoice.repeating : null,
    );
    if (choice == null || !context.mounted) {
      return;
    }
    await _openChoice(context, choice);
  }

  /// X13: the main number on Home. The sheet shows the four current values and
  /// returns the choice; the Home hero follows the notifier.
  Future<void> _openMainNumber(BuildContext context) async {
    HomeSummary? summary;
    try {
      summary = await _home?.load();
    } on Object {
      summary = null;
    }
    if (!context.mounted) {
      return;
    }
    final chosen = await showMainNumberSheet(
      context,
      selected: _homeMainNumber.value,
      summary: summary,
      today: paymentToday(),
    );
    if (chosen == null || !context.mounted) {
      return;
    }
    _homeMainNumber.value = chosen;
    await _onHomeMainNumberChanged?.call(chosen);
  }

  /// X40b: About net worth. Reads the Wealth view for the parts and the
  /// coverage; a failed read still opens the sheet with Missing values.
  Future<void> _openAbout(BuildContext context) async {
    WealthView? view;
    NetWorthBridgeResult? bridge;
    try {
      view = await _wealth.load(WealthPeriod.oneMonth);
    } on Object {
      view = null;
    }
    try {
      bridge = await _netWorthBridge?.call();
    } on Object {
      bridge = null;
    }
    if (!context.mounted) {
      return;
    }
    await showAboutNetWorthSheet(
      context,
      today: paymentToday(),
      currencyCode: _mainCurrency,
      accountCount: view?.accountCount ?? 0,
      view: view,
      bridge: bridge,
    );
  }

  /// X14: the available breakdown. Reads the summary again so the sheet shows
  /// the same numbers as the current Home.
  Future<void> _openAvailable(BuildContext context) async {
    HomeSummary? summary;
    try {
      summary = await _home?.load();
    } on Object {
      summary = null;
    }
    if (summary == null || !context.mounted) {
      return;
    }
    await showAvailableSheet(
      context,
      summary: summary,
      today: paymentToday(),
    );
  }

  /// HOME-EMPTY: the Add chooser on the first Home load with no record. It
  /// opens once per app session; the centre Add stays available.
  Future<void> _promptFirstItem(BuildContext context) async {
    if (_emptyHomePromptShown) {
      return;
    }
    _emptyHomePromptShown = true;
    final l = AppLocalizations.of(context);
    final choice = await showAddChooser(context, sectionLabel: l.tabHome);
    if (choice == null || !context.mounted) {
      return;
    }
    await _openChoice(context, choice);
  }

  /// Opens the form of one Add choice and waits for its return, so the Home
  /// summary can reload.
  Future<void> _openChoice(BuildContext context, AddChoice choice) async {
    switch (choice) {
      case AddChoice.account:
        await context.push(AppRoute.addAsset.path);
      case AddChoice.expense:
        await context.push(AppRoute.paymentAdd.path);
      case AddChoice.income:
        await context.push(
          AppRoute.paymentAdd.path,
          extra: PaymentKind.income,
        );
      case AddChoice.transfer:
        await context.push(AppRoute.transferAdd.path);
      case AddChoice.importFile:
        await context.push(AppRoute.importHub.path);
      case AddChoice.repeating:
        await context.push(AppRoute.scheduleEditor.path);
    }
  }

  /// A tab select opens the section root (SPEC 5.1); a re-select logs and
  /// stays on the root.
  void selectTab(Section section, BuildContext context) {
    final target = switch (section) {
      Section.home => AppRoute.home.path,
      Section.spending => AppRoute.spending.path,
      Section.wealth => AppRoute.wealth.path,
      Section.plan => AppRoute.plan.path,
      Section.income => AppRoute.home.path,
    };
    final current = GoRouterState.of(context).matchedLocation;
    if (current == target) {
      onLog?.call(RouterLogEvent.tabReselect);
    }
    GoRouter.of(context).go(target);
  }

  /// Exposes the pending target for tests.
  String? get pendingLocationForTest => _pendingLocation;
}

/// A neutral placeholder until T10 builds the screens. No amounts, no data.
/// A neutral placeholder for the debug gallery route until T11 ships the
/// design gallery route. No amounts, no data.
final class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.tokens.surfacePage,
      child: const SizedBox.expand(),
    );
  }
}

/// X42: the type query value, or null when it is absent or unknown.
AccountKind? _accountKind(String? name) {
  for (final kind in AccountKind.values) {
    if (kind.name == name) {
      return kind;
    }
  }
  return null;
}
