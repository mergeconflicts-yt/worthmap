// P4-22 (SPEC 14; SCREENS X83; flow F20; DECISIONS `CLOSED-G11`): private
// recovery.
//
// The screen lists the sealed snapshots, writes one and restores one after a
// confirmation. It writes no file and reads no database; the gateway owns
// every path. No export, share, folder chooser or sync control exists here.
//
// DECISION-PENDING: X83-SCHEDULE. The weekly toggle stores the choice; the
// background runner is a later worker.
library;

import 'package:flutter/widgets.dart';

import '../../app/recovery_gateway.dart';
import '../../core/dates.dart';
import '../../design/design.dart';
import '../../l10n/generated/app_localizations.dart';

/// X83: the local recovery screen.
class X83Backup extends StatefulWidget {
  const X83Backup({
    required this.gateway,
    required this.onBack,
    this.onRestored,
    this.view,
    super.key,
  });

  final RecoveryGateway gateway;

  /// Back. Writes nothing.
  final VoidCallback onBack;

  /// Runs after a successful restore. The app composition reopens the router
  /// over the restored database.
  final Future<void> Function()? onRestored;

  /// Test and golden seam: a prepared view.
  final RecoveryView? view;

  @override
  State<X83Backup> createState() => _X83BackupState();
}

class _X83BackupState extends State<X83Backup> {
  RecoveryView? _view;
  bool _loading = true;
  bool _busy = false;
  String? _notice;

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

  Future<void> _makeSnapshot() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    final failure = await widget.gateway.makeSnapshot();
    await _load();
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _notice = failure == null
          ? AppLocalizations.of(context).x83SnapshotMade
          : _failureText(AppLocalizations.of(context), failure);
    });
  }

  Future<void> _restore() async {
    final view = _view;
    if (_busy || view == null || view.snapshots.isEmpty) {
      return;
    }
    final l = AppLocalizations.of(context);
    final label = await showAppSheet<String>(
      context,
      title: l.x83RestoreSheetTitle,
      semanticLabel: l.x83RestoreSheetSpoken,
      children: <Widget>[
        Text(
          l.x83RestoreSheetLine,
          style: AppText.body.copyWith(color: context.tokens.textSecondary),
        ),
        for (final snapshot in view.snapshots)
          SelectRow(
            name: formatWeekdayDate(snapshot.createdAt),
            line: l.x83SnapshotLine(formatClock(snapshot.createdAt)),
            value: formatBytes(snapshot.bytes),
            onTap: () => Navigator.of(context).pop(snapshot.label),
            semanticLabel: l.x83SnapshotSpoken(
              formatWeekdayDate(snapshot.createdAt),
              formatClock(snapshot.createdAt),
              formatBytes(snapshot.bytes),
            ),
          ),
      ],
    );
    if (label == null || !mounted) {
      return;
    }

    setState(() {
      _busy = true;
      _notice = null;
    });
    final (preview, failure) = await widget.gateway.prepareRestore(label);
    if (!mounted) {
      return;
    }
    if (preview == null) {
      setState(() {
        _busy = false;
        _notice = _failureText(
          l,
          failure ?? RecoveryFailure.invalidSnapshot,
        );
      });
      return;
    }

    final confirm = await showAppSheet<bool>(
      context,
      title: l.x83ConfirmTitle,
      semanticLabel: l.x83ConfirmSpoken,
      children: <Widget>[
        Text(
          l.x83ConfirmLine(
            formatWeekdaySentenceDate(preview.createdAt),
            formatClock(preview.createdAt),
            formatBytes(preview.bytes),
          ),
          style: AppText.body,
        ),
        Text(
          l.x83ConfirmFacts(preview.accountCount, preview.paymentCount),
          style: AppText.line.copyWith(color: context.tokens.textSecondary),
        ),
        Text(
          l.x83ConfirmReplace,
          style: AppText.caption.copyWith(color: context.tokens.textSecondary),
        ),
        AppButton(
          label: l.x83ConfirmRestore,
          variant: AppButtonVariant.destructive,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        AppButton(
          label: l.x83Cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
    if (!mounted) {
      return;
    }
    if (confirm != true) {
      await widget.gateway.cancelRestore(preview);
      setState(() => _busy = false);
      return;
    }

    final result = await widget.gateway.applyRestore(preview);
    if (!mounted) {
      return;
    }
    if (result != null) {
      setState(() {
        _busy = false;
        _notice = _failureText(l, result);
      });
      if (result == RecoveryFailure.switchFailed) {
        // The active database was closed before the switch. Reopen the
        // previous file so the current data stays available.
        await widget.onRestored?.call();
      }
      return;
    }
    setState(() {
      _busy = false;
      _notice = l.x83Restored;
    });
    await widget.onRestored?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tokens = context.tokens;
    final role = tokens.role(context.section);
    final view = _view;
    final latest = view?.latest;

    return DetailScreen(
      header: ScreenHeader(
        title: l.x83Title,
        dateLine: l.x83SubLine,
        leading: AppIconButton(
          icon: AppIcons.back,
          variant: AppIconButtonVariant.onPage,
          semanticLabel: l.x80Back,
          onPressed: widget.onBack,
        ),
      ),
      children: <Widget>[
        Text(
          l.x83HeroKicker,
          style: AppText.labelCaps.copyWith(color: role.text),
        ),
        const VSpace(Space.s),
        if (_loading)
          Text(l.spendingLoading, style: AppText.body)
        else if (view == null)
          Text(
            l.x83Unavailable,
            style: AppText.body.copyWith(color: tokens.textSecondary),
          )
        else ...<Widget>[
          Text(
            latest == null
                ? l.x83NoSnapshot
                : l.x83LastSnapshot(
                    formatWeekdaySentenceDate(latest.createdAt),
                  ),
            style: AppText.titleScreen,
          ),
          const VSpace(Space.s),
          Text(
            latest == null
                ? l.x83NoSnapshotLine
                : l.x83HeroLine(
                    formatClock(latest.createdAt),
                    formatBytes(latest.bytes),
                  ),
            style: AppText.line.copyWith(color: tokens.textSecondary),
          ),
          const VSpace(Space.xl),
          _schedule(l, view),
          const VSpace(Space.l),
          _snapshots(l, view),
          const VSpace(Space.l),
          AppButton(
            label: l.x83MakeNow,
            onPressed: _busy ? null : _makeSnapshot,
          ),
          const VSpace(Space.m),
          AppButton(
            label: l.x83Restore,
            variant: AppButtonVariant.ghost,
            onPressed: _busy || view.snapshots.isEmpty ? null : _restore,
          ),
          const VSpace(Space.s),
          Text(
            l.x83RestoreCaption,
            style: AppText.caption.copyWith(color: tokens.textSecondary),
          ),
          if (_notice != null) ...<Widget>[
            const VSpace(Space.m),
            Text(
              _notice!,
              style: AppText.line.copyWith(color: tokens.textSecondary),
            ),
          ],
          const VSpace(Space.xl),
          GlassCard(
            title: l.x83CannotTitle,
            child: Text(
              l.x83CannotLine,
              style: AppText.line.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _schedule(AppLocalizations l, RecoveryView view) {
    return GlassCard(
      title: l.x83ScheduleTitle,
      child: Column(
        children: <Widget>[
          ToggleRow(
            name: l.x83Weekly,
            description: l.x83WeeklyLine,
            value: view.weekly,
            semanticLabel: l.x83WeeklySpoken,
            onChanged: (value) => _setWeekly(value),
          ),
          SelectRow(
            name: l.x83HowOften,
            value: l.x83EveryWeek,
            chevron: false,
          ),
          SelectRow(
            name: l.x83Keep,
            value: l.x83KeepValue,
            chevron: false,
          ),
        ],
      ),
    );
  }

  Future<void> _setWeekly(bool value) async {
    final view = _view;
    if (view == null) {
      return;
    }
    setState(() {
      _view = RecoveryView(snapshots: view.snapshots, weekly: value);
    });
    await widget.gateway.setWeekly(value);
  }

  Widget _snapshots(AppLocalizations l, RecoveryView view) {
    final shown = view.snapshots.take(3).toList(growable: false);
    final oldest = view.snapshots.length > 3 ? view.snapshots.last : null;
    return GlassCard(
      title: l.x83SnapshotsTitle,
      meta: l.x83SnapshotsMeta(view.snapshots.length),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (shown.isEmpty)
            SelectRow(
              name: l.x83NoSnapshot,
              chevron: false,
            )
          else
            for (final snapshot in shown)
              SelectRow(
                name: formatWeekdayDate(snapshot.createdAt),
                line: l.x83SnapshotLine(formatClock(snapshot.createdAt)),
                value: formatBytes(snapshot.bytes),
                chevron: false,
                semanticLabel: l.x83SnapshotSpoken(
                  formatWeekdayDate(snapshot.createdAt),
                  formatClock(snapshot.createdAt),
                  formatBytes(snapshot.bytes),
                ),
              ),
          if (oldest != null) ...<Widget>[
            const VSpace(Space.s),
            Text(
              l.x83AndMore(
                view.snapshots.length - 3,
                formatDate(
                  LocalDate(
                    oldest.createdAt.year,
                    oldest.createdAt.month,
                    oldest.createdAt.day,
                  ),
                  DateStyle.short,
                ),
              ),
              style: AppText.caption.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
          const VSpace(Space.s),
          Text(
            l.x83MoreSnapshots,
            style: AppText.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  static String _failureText(AppLocalizations l, RecoveryFailure failure) {
    return switch (failure) {
      RecoveryFailure.keyAbsent => l.x83FailureKeyAbsent,
      RecoveryFailure.spaceShort => l.x83FailureSpace,
      RecoveryFailure.captureFailed => l.x83FailureCapture,
      RecoveryFailure.invalidSnapshot => l.x83FailureInvalid,
      RecoveryFailure.unsupportedSchema => l.x83FailureSchema,
      RecoveryFailure.stagingFailed => l.x83FailureStaging,
      RecoveryFailure.switchFailed => l.x83FailureSwitch,
      RecoveryFailure.missing => l.x83FailureMissing,
      RecoveryFailure.unavailable => l.x83Unavailable,
    };
  }
}
