// SPEC 6.9; SCREENS X70; DECISIONS `CLOSED-G10`, `CLOSE-PROGRESS`: the
// monthly close.
//
// Five steps. A skipped step is recorded and the month is closed only after
// "Save and finish" (`CLOSED-G10`). The screen formats every word; the plan
// carries counts and names only.
//
// DECISION-PENDING `X70-HERO-TIME`: the reference hero shows a time ("6 min").
// No measured duration exists, so the hero shows the step and a five-part
// meter instead.
//
// `X70-STEP-ACTIONS` (closed 2026-12-09): a step row opens its own screen.
// The open-items step has no screen, so its row stays informational.
library;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../design/design.dart';
import '../../domain/month_close/month_close.dart';
import '../../l10n/generated/app_localizations.dart';
import 'close_summary.dart';

/// The X70 read: the plan of one month close.
final class CloseScreenView {
  const CloseScreenView({
    required this.plan,
    required this.currencyCode,
    required this.saved,
  });

  final MonthClosePlan plan;
  final String currencyCode;

  /// True when a saved revision exists (`CLOSED-G10`).
  final bool saved;
}

/// The close screens' data port.
abstract interface class CloseScreenGateway {
  /// The plan of the close month, or null when the read is unavailable.
  Future<CloseScreenView?> load();

  /// X71: the saved month summary, or null when it is unavailable.
  Future<MonthSummary?> summary();

  /// Records one skipped step. It writes progress only, never a revision.
  Future<void> skip(CloseStepKind kind);

  /// "Save and finish": the progress row and one immutable revision.
  Future<void> save();
}

/// The release default until the vault composition supplies the read.
final class UnavailableCloseScreenGateway implements CloseScreenGateway {
  const UnavailableCloseScreenGateway();

  @override
  Future<CloseScreenView?> load() async => null;

  @override
  Future<MonthSummary?> summary() async => null;

  @override
  Future<void> skip(CloseStepKind kind) async {}

  @override
  Future<void> save() async {}
}

/// X70: the close plan.
class X70Close extends StatefulWidget {
  const X70Close({
    required this.gateway,
    required this.onClose,
    required this.onSaved,
    this.onOpenStep,
    this.today,
    this.view,
    super.key,
  });

  final CloseScreenGateway gateway;

  /// Close (X): writes nothing.
  final VoidCallback onClose;

  /// The save step: opens X71, which carries "Save and finish" (SCREENS X71).
  final VoidCallback onSaved;

  /// Opens the screen of one step. Null keeps every row informational. The
  /// open-items step has no screen and never calls this.
  final ValueChanged<CloseStepKind>? onOpenStep;

  /// The local today, for the month label.
  final LocalDate? today;

  /// Test and golden seam: a prepared plan.
  final CloseScreenView? view;

  @override
  State<X70Close> createState() => _X70CloseState();
}

class _X70CloseState extends State<X70Close> {
  CloseScreenView? _view;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.view != null) {
      _view = widget.view;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final view = await widget.gateway.load();
      if (mounted) {
        setState(() {
          _view = view;
          _loading = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _skip(CloseStepKind kind) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.gateway.skip(kind);
      await _load();
    } on Object {
      // A failed skip keeps the step open; the screen stays usable.
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final view = _view;
    // CLOSED-G10: a close with a missing statement is still a valid close, so
    // the save step does not wait for the earlier steps. The revision records
    // what the close covered, and the steps the person did not do stay Missing
    // or open in its coverage.
    final canSave = view != null && !_busy;
    return FormScreen(
      close: AppIconButton(
        icon: AppIcons.close,
        variant: AppIconButtonVariant.onPage,
        semanticLabel: l.x70Close,
        onPressed: widget.onClose,
      ),
      primaryAction: AppButton(
        label: l.x70SaveStep,
        onPressed: canSave ? widget.onSaved : null,
      ),
      children: <Widget>[
        if (_loading)
          Text(l.spendingLoading, style: AppText.caption)
        else if (view == null)
          Text(l.x70Unavailable, style: AppText.bodyStrong)
        else ...<Widget>[
          _hero(l, view),
          _steps(l, view.plan),
          Text(
            l.x70Caption,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _hero(AppLocalizations l, CloseScreenView view) {
    final plan = view.plan;
    final index = plan.currentIndex;
    final settled = plan.steps.where((step) => step.settled).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l.x70Kicker(monthLabel(plan.month)).toUpperCase(),
          style: AppText.labelCaps.copyWith(
            color: context.tokens.role(context.section).text,
          ),
        ),
        const VSpace(Space.xs),
        Text(l.x70Title(monthLabel(plan.month)), style: AppText.titleScreen),
        const VSpace(Space.xs),
        Text(
          l.x70Step(index + 1, plan.steps.length),
          style: AppText.bodyStrong,
        ),
        const VSpace(Space.s),
        CapsuleMeter(
          value: settled,
          limit: plan.steps.length,
          spokenLabel: l.x70MeterSpoken(settled, plan.steps.length),
        ),
      ],
    );
  }

  Widget _steps(AppLocalizations l, MonthClosePlan plan) {
    final current = plan.currentIndex;
    return GlassCard(
      title: l.x70Steps,
      meta: '${plan.steps.length}',
      child: Column(
        children: <Widget>[
          for (var index = 0; index < plan.steps.length; index++)
            Builder(
              builder: (BuildContext context) {
                final step = plan.steps[index];
                final opens = _opens(step.kind);
                return SelectRow(
                  name: l.x70StepName(index + 1, _stepName(l, step)),
                  line: _stepLine(l, step),
                  leading: step.done
                      ? const IconTile(
                          icon: AppIcons.check,
                          variant: IconTileVariant.neutral,
                        )
                      : null,
                  chevron: opens,
                  semanticLabel: opens
                      ? '${_stepSpoken(l, plan, index, current)}. '
                          '${l.x70OpenStep}'
                      : _stepSpoken(l, plan, index, current),
                  onTap:
                      opens ? () => widget.onOpenStep?.call(step.kind) : null,
                  trailing: step.canSkip && !_busy
                      ? AppButton(
                          label: l.x70Skip,
                          variant: AppButtonVariant.ghost,
                          compact: true,
                          fullWidth: false,
                          onPressed: () => _skip(step.kind),
                        )
                      : null,
                );
              },
            ),
        ],
      ),
    );
  }

  bool _opens(CloseStepKind kind) =>
      widget.onOpenStep != null && kind != CloseStepKind.openItems;

  static String _stepName(AppLocalizations l, CloseStep step) =>
      switch (step.kind) {
        CloseStepKind.statements => l.x70StepStatements,
        CloseStepKind.inbox => l.x70StepInbox,
        CloseStepKind.valueUpdates => l.x70StepValues,
        CloseStepKind.openItems => l.x70StepItems,
        CloseStepKind.save => l.x70StepSave,
      };

  String _stepLine(AppLocalizations l, CloseStep step) {
    return switch (step.kind) {
      CloseStepKind.statements => step.missingNames.isEmpty
          ? l.x70AllReceived
          : l.x70StatementsLine(
              (step.total ?? step.missingNames.length) -
                  step.missingNames.length,
              step.total ?? step.missingNames.length,
              step.missingNames.join(', '),
            ),
      CloseStepKind.inbox => l.x70InboxLine(step.count ?? 0),
      CloseStepKind.valueUpdates => step.missingNames.isEmpty
          ? l.x70AllCurrent
          : l.x70StaleLine(step.missingNames.join(', ')),
      CloseStepKind.openItems => l.x70OpenItemsLine(
          step.count == null ? l.wealthMissing : '${step.count}',
          step.secondCount == null ? l.wealthMissing : '${step.secondCount}',
        ),
      CloseStepKind.save => l.x70SaveLine,
    };
  }

  String _stepSpoken(
    AppLocalizations l,
    MonthClosePlan plan,
    int index,
    int current,
  ) {
    final step = plan.steps[index];
    final state = step.done
        ? l.x70Done
        : step.skipped
            ? l.x70Skipped
            : index == current
                ? l.x70Current
                : l.x70Next;
    return '${l.x70StepName(index + 1, _stepName(l, step))}. $state';
  }
}

/// The month in the screen's words, for example "September 2026".
String monthLabel(LocalDate month) => formatMonthLongYear(month);
