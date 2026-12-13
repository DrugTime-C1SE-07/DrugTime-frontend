import 'dart:async';

import 'package:flutter/material.dart';
import '../../../home/presentation/widgets/home_dose_timeline.dart'
    show showScheduledDose;

import '../../../../app/app_shell.dart';
import '../../../../app/router.dart';
import '../../../home/presentation/scene/greeting_name.dart';
import '../../../home/presentation/scene/home_pet_signals.dart';
import '../../../home/presentation/scene/living_banner.dart';
import '../../../home/presentation/widgets/home_shortcuts.dart';
import '../../../notification_inbox/notification_inbox_screen.dart';
import '../../../profile/presentation/state/profile_controller.dart';
import '../widgets/simple_mode_dose_carousel.dart';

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
import '../../../medication/domain/entities/medication.dart';
import '../../../medication/presentation/state/medication_controller.dart';
import '../../domain/simple_mode_next_dose.dart';
import '../state/simple_mode_controller.dart';
import '../widgets/simple_mode_feedback.dart';
import '../widgets/simple_mode_scaling.dart';

/// Patient home with large type and one scheduled dose visible at a time.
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
  Timer? _clockTick;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _clockTick = Timer.periodic(const Duration(minutes: 1), (_) {
      final schedule =
          context.getInheritedWidgetOfExactType<HomeScheduleScope>()?.notifier;
      final now = _now(schedule);
      if (_dayOf(now) != _viewDay) {
        unawaited(_retry());
      } else {
        setState(() {});
      }
    });
  }

  DateTime? _viewDay;

  static DateTime _dayOf(DateTime now) =>
      DateUtils.dateOnly(HistoryFormat.vietnam(now));

  @override
  void dispose() {
    _clockTick?.cancel();
    super.dispose();
  }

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
      _offlinePendingKeys.clear();
      _feedbackMessage = null;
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

    final accessRevision = HomeScheduleScope.maybeOf(context)?.accessRevision;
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
      if (!mounted ||
          auth?.currentSession?.userId != patientId ||
          HomeScheduleScope.maybeOf(context)?.accessRevision !=
              accessRevision) {
        return;
      }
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
    if (!next.canConfirm ||
        !HomeScheduleController.canConfirm(next.dose, _now(schedule))) {
      return;
    }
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

    _viewDay = _dayOf(now);
    final useOffline = (schedule == null || schedule.failed) &&
        _offlineDoses != null &&
        _offlineDoses!.isNotEmpty;
    final doses = (useOffline
            ? _offlineDoses!
            : (schedule?.day?.doses ?? const <HistoryDose>[]))
        .where((dose) => _dayOf(dose.scheduledAt) == _viewDay)
        .where((dose) => showScheduledDose(context, dose, now,
            confirmed: schedule?.isPending(dose) ?? false))
        .toList()
      ..sort((a, b) {
        final byTime = a.scheduledAt.compareTo(b.scheduledAt);
        return byTime != 0 ? byTime : a.scheduleId.compareTo(b.scheduleId);
      });
    final next = SimpleModeNextDoseSelector.selectNext(doses: doses, now: now);
    final medications = context
            .dependOnInheritedWidgetOfExactType<MedicationScope>()
            ?.notifier
            ?.medications ??
        const <Medication>[];
    final cards = [
      for (final dose in doses)
        _describeDose(dose, now, schedule, useOffline, medications),
    ];
    final isLoading =
        cards.isEmpty && ((schedule?.loading ?? false) || _loadingOffline);
    final hasError = cards.isEmpty && !isLoading && (schedule?.failed ?? false);
    final day = schedule?.day;
    final summary =
        useOffline || day == null || DateUtils.dateOnly(day.date) != _viewDay
            ? null
            : day.summary;
    final completed = summary == null
        ? cards
            .where((card) => switch (card.dose.status) {
                  HistoryDoseStatus.taken || HistoryDoseStatus.late => true,
                  _ => false,
                })
            .length
        : summary.taken + summary.late;
    final profile =
        context.dependOnInheritedWidgetOfExactType<ProfileScope>()?.notifier;

    return Scaffold(
      backgroundColor: SimpleModeColors.surfaceMuted,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) => LivingBanner(
                        now: now,
                        height: constraints.maxHeight,
                        showPet: false,
                        signals: HomePetSignals.from(schedule, now),
                        title: (context, ink, at) {
                          final greeting = homeGreeting(at);
                          return Text(
                            greetingLine(
                                greeting.text, profile?.profile?.fullName),
                            key: const Key('home-greeting'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style:
                                SimpleModeTextStyles.title.copyWith(color: ink),
                          );
                        },
                        trailing: InboxBellButton(
                          icon: const Icon(Icons.notifications_outlined),
                          onPressed: () => Navigator.pushNamed(
                              context, AppRoutes.notificationInbox),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 64 +
                            MediaQuery.textScalerOf(context).scale(24) * 2.6,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Material(
                              color: SimpleModeColors.surface,
                              borderRadius: BorderRadius.circular(24),
                              child: Padding(
                                key: const Key('simple-mode-dose-progress'),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                child: Text(
                                  summary == null && useOffline
                                      ? 'Lịch lưu trên máy'
                                      : '$completed/${summary?.total ?? cards.length} liều',
                                  style: SimpleModeTextStyles.bodyStrong,
                                ),
                              ),
                            ),
                            FilledButton(
                              key: const Key('simple-mode-exit-button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: SimpleModeColors.surface,
                                foregroundColor: SimpleModeColors.ink,
                                minimumSize: const Size(48, 48),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _requestExit(simpleMode),
                              child: const Text('Tắt chế độ đơn giản',
                                  textAlign: TextAlign.center),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HomeShortcuts(
                      large: true,
                      onAdd: _openAddMedication,
                      onMealSuggestion: () => Navigator.pushNamed(
                          context, AppRoutes.mealSuggestion),
                      onFamily: () => AppShell.showTab(context, AppTab.family),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Lịch hôm nay',
                            style: SimpleModeTextStyles.title),
                        TextButton(
                          onPressed: () =>
                              AppShell.showTab(context, AppTab.reminders),
                          child: const Text('Xem lịch ›'),
                        ),
                      ],
                    ),
                    if (_feedbackMessage != null) ...[
                      _buildFeedbackBanner(),
                      const SizedBox(height: 12),
                    ],
                    if (isLoading)
                      _buildLoadingCard()
                    else if (hasError)
                      _buildErrorCard()
                    else if (cards.isEmpty)
                      _buildEmptyCard()
                    else ...[
                      if (summary != null &&
                          completed == summary.total &&
                          completed > 0)
                        _buildAllDoneCard(),
                      SimpleModeDoseCarousel(
                        key: ValueKey(_viewDay),
                        doses: cards,
                        nextDose: next?.dose,
                        saving: useOffline
                            ? _offlineSaving
                            : (schedule?.saving ?? false),
                        onConfirm: (card) =>
                            _confirmNext(card, schedule, useOffline),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  SimpleModeNextDose _describeDose(
    HistoryDose dose,
    DateTime now,
    HomeScheduleController? controller,
    bool useOffline,
    List<Medication> medications,
  ) {
    final schedule = useOffline
        ? _offlineSchedules[dose.scheduleId]
        : controller?.scheduleOf(dose.scheduleId);
    // Meal timing belongs to a user's medication plan, not to the catalog drug.
    final medication = medications.where((medication) {
      if (schedule != null) {
        return medication.id == '${schedule.userMedicationId}';
      }
      return medication.schedules.any((entry) => entry.id == dose.scheduleId);
    }).firstOrNull;
    final pendingSync = useOffline
        ? _offlinePendingKeys
            .contains((dose.scheduleId, dose.scheduledAt.toUtc()))
        : (controller?.isPending(dose) ?? false);
    return SimpleModeNextDoseSelector.describe(
      dose,
      now: now,
      schedule: schedule,
      medication: medication,
      pendingSync: pendingSync,
    );
  }

  Future<void> _openAddMedication() async {
    await Navigator.pushNamed(context, AppRoutes.addMedication);
    if (mounted) await _retry();
  }

  Future<void> _requestExit(SimpleModeController controller) async {
    final exit = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Tắt chế độ đơn giản?',
                  style: SimpleModeTextStyles.title),
              const SizedBox(height: 8),
              const Text('Chữ sẽ nhỏ lại và có nhiều nút hơn.',
                  style: SimpleModeTextStyles.body),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, false),
                child: const Text('Giữ chế độ đơn giản'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                key: const Key('simple-mode-exit-confirm'),
                onPressed: () => Navigator.pop(sheetContext, true),
                child: const Text('Tắt, dùng giao diện đầy đủ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && exit == true) await controller.setEnabled(false);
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
