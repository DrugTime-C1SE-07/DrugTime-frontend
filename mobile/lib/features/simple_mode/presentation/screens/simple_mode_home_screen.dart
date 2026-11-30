import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../../core/contracts/dose_outbox.dart';
import '../../../../core/notification/reminder_scheduler.dart';
import '../../../../core/storage/local_db/local_medication_store.dart';
import '../../../../core/storage/local_db/local_models.dart';
import '../../../../core/sync/sync_engine.dart';
import '../../../adherence_history/domain/entities/adherence_history.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../auth/presentation/state/auth_controller.dart';
import '../../../home/presentation/home_schedule_controller.dart';
import '../../../home/presentation/widgets/home_dose_timeline.dart';
import '../../domain/simple_mode_next_dose.dart';
import '../state/simple_mode_controller.dart';
import '../widgets/simple_mode_feedback.dart';
import '../widgets/simple_mode_scaling.dart';

/// Simplified home screen showing only the next dose and one large confirm button.
class SimpleModeHomeScreen extends StatefulWidget {
  const SimpleModeHomeScreen({
    super.key,
    this.localMedicationStore,
    this.doseOutbox,
    this.reminderScheduler,
    this.syncEngine,
    this.feedback,
    this.clock,
  });

  final LocalMedicationStore? localMedicationStore;
  final DoseOutbox? doseOutbox;
  final ReminderScheduler? reminderScheduler;
  final DoseOutboxSyncEngine? syncEngine;
  final SimpleModeFeedback? feedback;
  final DateTime Function()? clock;

  @override
  State<SimpleModeHomeScreen> createState() => _SimpleModeHomeScreenState();
}

class _SimpleModeHomeScreenState extends State<SimpleModeHomeScreen> {
  bool _started = false;
  int? _lastAccessRevision;
  bool _loadingOffline = false;
  bool _offlineSaving = false;
  List<HistoryDose>? _offlineDoses;
  Map<int, LocalMedicationSchedule> _offlineSchedules = {};
  final Set<(int, DateTime)> _offlinePendingKeys = {};

  String? _feedbackMessage;
  bool _feedbackIsError = false;
  bool _feedbackIsPending = false;

  SimpleModeFeedback get _feedback =>
      widget.feedback ?? const SystemSimpleModeFeedback();

  DateTime _now(HomeScheduleController? schedule) =>
      (widget.clock ?? schedule?.clock ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final schedule = HomeScheduleScope.maybeOf(context);
    final rev = schedule?.accessRevision;
    if (!_started) {
      _started = true;
      _lastAccessRevision = rev;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureLoaded();
      });
    } else if (rev != null && rev != _lastAccessRevision) {
      _lastAccessRevision = rev;
      _offlineDoses = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureLoaded();
      });
    } else if (schedule?.failed == true &&
        widget.localMedicationStore != null &&
        _offlineDoses == null &&
        !_loadingOffline) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_loadOfflineFallback());
      });
    }
  }

  Future<void> _ensureLoaded() async {
    final schedule = HomeScheduleScope.maybeOf(context);
    if (schedule != null &&
        !schedule.loading &&
        !schedule.failed &&
        schedule.day == null) {
      await schedule.load();
    }
    if (!mounted) return;
    if ((schedule == null || schedule.failed) &&
        widget.localMedicationStore != null) {
      await _loadOfflineFallback();
    }
  }

  Future<void> _loadOfflineFallback() async {
    final store = widget.localMedicationStore;
    if (store == null || _loadingOffline) return;
    final auth = context.getInheritedWidgetOfExactType<AuthScope>()?.notifier;
    final patientId = auth?.currentSession?.userId;
    if (patientId == null) return;

    setState(() => _loadingOffline = true);
    try {
      final schedule = HomeScheduleScope.maybeOf(context);
      final now = _now(schedule);
      final active = await store.getActiveSchedules(patientId: patientId);
      final doses = await SimpleModeOfflineDoseLoader.loadTodayPending(
        store: store,
        patientId: patientId,
        now: now,
      );
      if (!mounted) return;
      setState(() {
        _offlineSchedules = {for (final s in active) s.id: s};
        _offlineDoses = doses;
      });
    } finally {
      if (mounted) setState(() => _loadingOffline = false);
    }
  }

  Future<void> _retry() async {
    setState(() {
      _offlineDoses = null;
      _feedbackMessage = null;
    });
    final schedule = HomeScheduleScope.maybeOf(context);
    if (schedule != null) {
      await schedule.load();
    }
    if (!mounted) return;
    if (schedule == null || schedule.failed) {
      await _loadOfflineFallback();
    }
  }

  Future<void> _confirmNext(
    SimpleModeNextDose next,
    HomeScheduleController? schedule,
    bool usingOfflineFallback,
  ) async {
    if (!next.canConfirm) return;
    if (!usingOfflineFallback && schedule != null) {
      if (schedule.saving || schedule.isPending(next.dose)) return;
      final beforeConfirmed = schedule.confirmedSeq;
      final beforeFailed = schedule.confirmFailedSeq;
      await schedule.confirm(next.dose);
      if (!mounted) return;
      if (schedule.confirmFailedSeq > beforeFailed) {
        await _feedback.confirmError();
        if (!mounted) return;
        setState(() {
          _feedbackMessage =
              schedule.message ?? 'Chưa ghi nhận được liều. Hãy thử lại.';
          _feedbackIsError = true;
          _feedbackIsPending = false;
        });
      } else if (schedule.isPending(next.dose)) {
        await _feedback.confirmSuccess();
        if (!mounted) return;
        setState(() {
          _feedbackMessage = 'Đã lưu trên máy · Đang chờ đồng bộ';
          _feedbackIsError = false;
          _feedbackIsPending = true;
        });
      } else if (schedule.confirmedSeq > beforeConfirmed) {
        await _feedback.confirmSuccess();
        if (!mounted) return;
        setState(() {
          _feedbackMessage = 'Đã ghi nhận đã uống!';
          _feedbackIsError = false;
          _feedbackIsPending = false;
        });
      }
      return;
    }

    // Offline local fallback via DoseOutbox directly.
    final outbox = widget.doseOutbox;
    final key = (next.dose.scheduleId, next.dose.scheduledAt.toUtc());
    if (outbox == null || _offlineSaving || _offlinePendingKeys.contains(key)) {
      return;
    }

    setState(() {
      _offlineSaving = true;
      _feedbackMessage = null;
    });
    try {
      final now = _now(schedule).toUtc();
      await outbox.enqueue(
        medicationScheduleId: next.dose.scheduleId,
        scheduledAt: next.dose.scheduledAt.toUtc(),
        takenAt: now,
      );
      try {
        await widget.reminderScheduler?.cancelOccurrence(
          scheduleId: next.dose.scheduleId,
          scheduledAt: next.dose.scheduledAt.toUtc(),
        );
      } catch (_) {}
      unawaited(widget.syncEngine?.syncNow());
      await _feedback.confirmSuccess();
      if (!mounted) return;
      setState(() {
        _offlinePendingKeys.add(key);
        _feedbackMessage = 'Đã lưu trên máy · Đang chờ đồng bộ';
        _feedbackIsError = false;
        _feedbackIsPending = true;
      });
    } catch (_) {
      await _feedback.confirmError();
      if (!mounted) return;
      setState(() {
        _feedbackMessage = 'Chưa ghi nhận được liều. Hãy thử lại.';
        _feedbackIsError = true;
        _feedbackIsPending = false;
      });
    } finally {
      if (mounted) setState(() => _offlineSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final simpleMode = SimpleModeScope.of(context);
    final schedule = HomeScheduleScope.maybeOf(context);
    final now = _now(schedule);

    final useOffline = (schedule == null || schedule.failed) &&
        _offlineDoses != null &&
        _offlineDoses!.isNotEmpty;
    final doses = useOffline
        ? _offlineDoses!
        : (schedule?.day?.doses ?? const <HistoryDose>[]);

    final next = SimpleModeNextDoseSelector.selectNext(
      doses: doses,
      now: now,
      scheduleOf: (id) =>
          useOffline ? _offlineSchedules[id] : schedule?.scheduleOf(id),
      medicationOf: (dose) => medicationOfDose(context, dose),
      isPendingSync: (dose) => useOffline
          ? _offlinePendingKeys
              .contains((dose.scheduleId, dose.scheduledAt.toUtc()))
          : (schedule?.isPending(dose) ?? false),
    );

    final isLoading =
        (schedule?.loading ?? false) || (_loadingOffline && next == null);
    final hasError = !isLoading &&
        next == null &&
        (schedule?.failed ?? false) &&
        !useOffline &&
        (_offlineDoses == null || _offlineDoses!.isEmpty);

    return Scaffold(
      backgroundColor: SimpleModeColors.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(SimpleModeSizes.spacingLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, simpleMode),
              const SizedBox(height: SimpleModeSizes.spacingLg),
              if (_feedbackMessage != null) ...[
                _buildFeedbackBanner(),
                const SizedBox(height: SimpleModeSizes.spacingMd),
              ],
              if (isLoading)
                _buildLoadingCard()
              else if (hasError)
                _buildErrorCard()
              else if (next != null)
                _buildNextDoseCard(context, next, schedule, now, useOffline)
              else if (doses.isNotEmpty)
                _buildAllDoneCard()
              else
                _buildEmptyCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, SimpleModeController simpleMode) {
    final minH = SimpleModeScaling.scaledTapTarget(context);
    return SimpleModeScalableRow(
      leading: Text(
        'Chế độ đơn giản',
        style:
            SimpleModeTextStyles.heading.copyWith(color: SimpleModeColors.ink),
      ),
      trailing: OutlinedButton.icon(
        key: const Key('simple-mode-exit-button'),
        onPressed: () => unawaited(simpleMode.setEnabled(false)),
        style: OutlinedButton.styleFrom(
          foregroundColor: SimpleModeColors.ink,
          backgroundColor: SimpleModeColors.surface,
          minimumSize: Size(SimpleModeSizes.minTapTarget, minH),
          side: const BorderSide(
            color: SimpleModeColors.border,
            width: SimpleModeSizes.borderWidth,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: SimpleModeSizes.spacingMd,
            vertical: SimpleModeSizes.spacingSm,
          ),
        ),
        icon: const Icon(Icons.close, size: 22, color: SimpleModeColors.ink),
        label: Text(
          'Thoát chế độ đơn giản',
          softWrap: true,
          style: SimpleModeTextStyles.bodyStrong.copyWith(
            color: SimpleModeColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildFeedbackBanner() {
    final bg = _feedbackIsError
        ? SimpleModeColors.dangerBg
        : _feedbackIsPending
            ? SimpleModeColors.infoBg
            : SimpleModeColors.safeBg;
    final fg = _feedbackIsError
        ? SimpleModeColors.danger
        : _feedbackIsPending
            ? SimpleModeColors.info
            : SimpleModeColors.safe;
    final icon = _feedbackIsError
        ? Icons.error_outline
        : _feedbackIsPending
            ? Icons.cloud_upload_outlined
            : Icons.check_circle_outline;

    return Semantics(
      liveRegion: true,
      child: SimpleModeContrastCard(
        key: const Key('simple-mode-feedback-banner'),
        backgroundColor: bg,
        borderColor: fg,
        padding: const EdgeInsets.all(SimpleModeSizes.spacingMd),
        child: Row(
          children: [
            Icon(icon, size: SimpleModeSizes.iconSize, color: fg),
            const SizedBox(width: SimpleModeSizes.spacingSm),
            Expanded(
              child: Text(
                _feedbackMessage!,
                softWrap: true,
                style: SimpleModeTextStyles.bodyStrong.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingCard() {
    return SimpleModeContrastCard(
      child: Column(
        children: [
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              strokeWidth: 4,
              color: SimpleModeColors.brand,
            ),
          ),
          const SizedBox(height: SimpleModeSizes.spacingMd),
          Text(
            'Đang tải liều thuốc kế tiếp…',
            textAlign: TextAlign.center,
            style: SimpleModeTextStyles.bodyStrong.copyWith(
              color: SimpleModeColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return SimpleModeContrastCard(
      backgroundColor: SimpleModeColors.dangerBg,
      borderColor: SimpleModeColors.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.error_outline,
                size: SimpleModeSizes.iconSize,
                color: SimpleModeColors.danger,
              ),
              const SizedBox(width: SimpleModeSizes.spacingSm),
              Expanded(
                child: Text(
                  'Không tải được lịch uống thuốc',
                  style: SimpleModeTextStyles.heading.copyWith(
                    color: SimpleModeColors.danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SimpleModeSizes.spacingLg),
          SimpleModeActionButton(
            key: const Key('simple-mode-retry-button'),
            label: 'Thử lại',
            icon: Icons.refresh,
            onPressed: _retry,
          ),
        ],
      ),
    );
  }

  Widget _buildNextDoseCard(
    BuildContext context,
    SimpleModeNextDose next,
    HomeScheduleController? schedule,
    DateTime now,
    bool useOffline,
  ) {
    final isSaving = useOffline ? _offlineSaving : (schedule?.saving ?? false);
    final timeStr = HistoryFormat.time(next.dose.scheduledAt);
    final label = next.isPendingSync
        ? 'Đã lưu · Đang chờ đồng bộ'
        : next.canConfirm
            ? 'Đến giờ uống thuốc'
            : nextDoseLabel(next.dose, now);

    final buttonLabel = next.isPendingSync
        ? 'Đã lưu · Đang chờ đồng bộ'
        : isSaving
            ? 'Đang ghi nhận…'
            : next.canConfirm
                ? 'Đã uống'
                : 'Chưa đến giờ uống';

    return SimpleModeContrastCard(
      backgroundColor: SimpleModeColors.surface,
      borderColor: SimpleModeColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: SimpleModeColors.brandTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SimpleModeSizes.spacingMd,
                vertical: SimpleModeSizes.spacingSm,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.access_time,
                    size: SimpleModeSizes.iconSize,
                    color: SimpleModeColors.brand,
                  ),
                  const SizedBox(width: SimpleModeSizes.spacingSm),
                  Expanded(
                    child: Text(
                      label,
                      softWrap: true,
                      style: SimpleModeTextStyles.bodyStrong.copyWith(
                        color: SimpleModeColors.brand,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: SimpleModeSizes.spacingLg),
          Text(
            timeStr,
            style: SimpleModeTextStyles.display.copyWith(
              fontSize: 40.0,
              height: 1.2,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: SimpleModeColors.ink,
            ),
          ),
          const SizedBox(height: SimpleModeSizes.spacingSm),
          Text(
            next.dose.medicationName,
            softWrap: true,
            style: SimpleModeTextStyles.title.copyWith(
              color: SimpleModeColors.ink,
            ),
          ),
          const SizedBox(height: SimpleModeSizes.spacingSm),
          Text(
            'Số lượng: ${next.dosageText}',
            softWrap: true,
            style: SimpleModeTextStyles.bodyStrong.copyWith(
              color: SimpleModeColors.inkMuted,
            ),
          ),
          const SizedBox(height: SimpleModeSizes.spacingXl),
          SimpleModeActionButton(
            key: const Key('simple-mode-confirm-button'),
            label: buttonLabel,
            icon: next.isPendingSync ? Icons.cloud_done_outlined : Icons.check,
            onPressed: (!next.canConfirm || isSaving)
                ? null
                : () => _confirmNext(next, schedule, useOffline),
          ),
        ],
      ),
    );
  }

  Widget _buildAllDoneCard() {
    return SimpleModeContrastCard(
      backgroundColor: SimpleModeColors.safeBg,
      borderColor: SimpleModeColors.safe,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 36,
                color: SimpleModeColors.safe,
              ),
              const SizedBox(width: SimpleModeSizes.spacingSm),
              Expanded(
                child: Text(
                  'Bạn đã uống hết thuốc hôm nay',
                  softWrap: true,
                  style: SimpleModeTextStyles.title.copyWith(
                    color: SimpleModeColors.safe,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SimpleModeSizes.spacingLg),
          SimpleModeActionButton(
            label: 'Làm mới',
            icon: Icons.refresh,
            onPressed: _retry,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    return SimpleModeContrastCard(
      backgroundColor: SimpleModeColors.surface,
      borderColor: SimpleModeColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.medication_outlined,
                size: 36,
                color: SimpleModeColors.brand,
              ),
              const SizedBox(width: SimpleModeSizes.spacingSm),
              Expanded(
                child: Text(
                  'Chưa có lịch uống thuốc',
                  softWrap: true,
                  style: SimpleModeTextStyles.title.copyWith(
                    color: SimpleModeColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SimpleModeSizes.spacingMd),
          Text(
            'Thoát chế độ đơn giản để thêm thuốc mới.',
            softWrap: true,
            style: SimpleModeTextStyles.body.copyWith(
              color: SimpleModeColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
