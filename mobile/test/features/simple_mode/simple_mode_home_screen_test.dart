import 'dart:async';

import 'package:drugtime_mobile/app/theme/simple_mode_theme.dart';
import 'package:drugtime_mobile/core/contracts/dose_outbox.dart';
import 'package:drugtime_mobile/core/notification/reminder_scheduler.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_medication_store.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/repositories/adherence_history_repository.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/living_banner.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_settings_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/data/simple_mode_store.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_home_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_reminder_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/widgets/simple_mode_feedback.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/widgets/simple_mode_scaling.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingFeedback implements SimpleModeFeedback {
  int successCount = 0;
  int errorCount = 0;

  @override
  Future<void> confirmSuccess() async => successCount++;

  @override
  Future<void> confirmError() async => errorCount++;
}

class _FakeHistoryRepo implements AdherenceHistoryRepository {
  _FakeHistoryRepo({this.shouldFail = false});

  final bool shouldFail;

  @override
  Future<AdherenceHistory> fetch({
    required DateTime from,
    required DateTime to,
    required HistoryMode mode,
  }) async {
    if (shouldFail) throw Exception('offline');
    return AdherenceHistory(
      patientId: 'p1',
      from: from,
      to: to,
      asOf: DateTime.utc(2026, 11, 30, 1, 0),
      mode: mode,
      summary: const AdherenceSummary(
        total: 0,
        taken: 0,
        late: 0,
        missed: 0,
        pending: 0,
        counted: 0,
        rate: null,
      ),
    );
  }
}

class _FakeScheduleSource implements ScheduleRemoteDataSource {
  _FakeScheduleSource(this.rows);

  final List<LocalMedicationSchedule> rows;

  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules({
    required String patientId,
  }) async =>
      rows;
}

class _FakeOutbox implements DoseOutbox {
  final List<int> enqueuedIds = [];

  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async {
    enqueuedIds.add(medicationScheduleId);
    return LocalDoseLog(
      clientUuid: 'uuid-${enqueuedIds.length}',
      medicationScheduleId: medicationScheduleId,
      scheduledAt: scheduledAt,
      takenAt: takenAt,
      status: DoseLogStatus.taken,
      syncState: DoseLogSyncState.pendingUpload,
      localUpdatedAt: takenAt,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeScheduler implements ReminderScheduler {
  @override
  Future<void> cancelAllForSchedule(int scheduleId) async {}

  @override
  Future<void> cancelOccurrence({
    int? scheduleId,
    int? medicationScheduleId,
    required DateTime scheduledAt,
  }) async {}

  @override
  Future<void> snooze({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime remindAt,
  }) async {}
}

LocalMedicationSchedule _schedule({
  required int id,
  required String name,
  String intakeTime = '08:00:00',
  String quantity = '2',
  String? strength = '500mg',
}) =>
    LocalMedicationSchedule(
      id: id,
      patientUserId: 'p1',
      userMedicationId: id * 10,
      medicationId: id * 100,
      medicationName: name,
      strengthText: strength,
      dosageForm: 'Viên nén',
      quantityPerDose: quantity,
      dosesPerDay: 1,
      intakeTime: intakeTime,
      daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
      reminderEnabled: true,
      effectiveFrom: DateTime.utc(2026, 1, 1),
      serverSyncedAt: DateTime.utc(2026, 1, 1),
    );

Future<SimpleModeController> _activeController() async {
  final store = MemorySimpleModeStore(true);
  final controller = SimpleModeController(store: store);
  await controller.load();
  return controller;
}

Widget _wrapHome({
  required SimpleModeController simpleMode,
  required HomeScheduleController schedule,
  MedicationController? medications,
  LocalMedicationStore? localStore,
  DoseOutbox? outbox,
  ReminderScheduler? scheduler,
  SimpleModeFeedback? feedback,
  DateTime Function()? clock,
  Size viewport = const Size(375, 812),
  double textScale = 1.0,
}) {
  final auth = AuthController(
    InMemoryAuthRepository(
      initialSession: AuthSession(
        userId: 'p1',
        accessToken: 'tok',
        expiresAt: DateTime.now().add(const Duration(days: 1)),
        profileComplete: true,
      ),
      simulatedDelay: Duration.zero,
    ),
  );
  final meds = medications ??
      MedicationController(InMemoryMedicationRepository(seed: []));

  return MediaQuery(
    data: MediaQueryData(
      size: viewport,
      textScaler: TextScaler.linear(textScale),
    ),
    child: AuthScope(
      controller: auth,
      child: MedicationScope(
        controller: meds,
        child: HomeScheduleScope(
          controller: schedule,
          child: SimpleModeScope(
            controller: simpleMode,
            child: MaterialApp(
              theme: buildSimpleModeTheme(),
              home: SimpleModeHomeScreen(
                localMedicationStore: localStore,
                doseOutbox: outbox,
                reminderScheduler: scheduler,
                feedback: feedback,
                clock: clock,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 11, 30, 1, 0); // 08:00 VN

  testWidgets(
      'TC-SM-07: opens the next dose, then browses the doses with a swipe or arrow',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);

    HistoryDose? confirmed;
    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(
            id: 1,
            name: 'Metformin',
            intakeTime: '08:00:00',
            quantity: '2',
            strength: '500mg'),
        _schedule(
            id: 2,
            name: 'Losartan',
            intakeTime: '08:15:00',
            quantity: '1',
            strength: '50mg'),
      ]),
      (_, dose) async {
        confirmed = dose;
        return HomeConfirmation.pending;
      },
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();
    const medication = Medication(
      id: '10',
      catalogId: '100',
      name: 'Metformin',
      activeIngredient: 'Metformin',
      strength: '500mg',
      unit: 'viên',
      dosePerIntake: 1,
      frequency: DoseFrequency.once,
      timing: IntakeTiming.afterMeal,
    );
    final medications = MedicationController(InMemoryMedicationRepository(
      seed: [
        medication,
        medication.copyWith(id: '100', timing: IntakeTiming.beforeMeal),
      ],
    ));
    addTearDown(medications.dispose);
    await medications.load();

    await tester.pumpWidget(
      _wrapHome(
        simpleMode: simpleMode,
        schedule: schedule,
        clock: () => now,
        medications: medications,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('Metformin'), findsOneWidget);
    expect(find.text('2 viên · Sau ăn'), findsOneWidget);
    expect(find.text('Losartan'), findsNothing);
    expect(find.byKey(const Key('simple-mode-confirm-button')), findsOneWidget);
    expect(find.text('Đã uống'), findsOneWidget);
    expect(find.byKey(const Key('simple-mode-exit-button')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    final carousel = find.byKey(const Key('simple-mode-dose-carousel'));
    await tester.ensureVisible(carousel);
    await tester.drag(carousel, const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(find.text('Losartan'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('1 · Chưa có hướng dẫn bữa ăn'), findsOneWidget);
    final confirm = find.byKey(const Key('simple-mode-confirm-button'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(confirmed?.scheduleId, 2);
    expect(confirmed?.scheduledAt.toUtc(), DateTime.utc(2026, 11, 30, 1, 15));
    final previous = find.byKey(const Key('simple-mode-previous-dose'));
    await tester.ensureVisible(previous);
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(find.text('Metformin'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-08 & TC-SM-09: confirm enqueues once (idempotent) + triggers feedback & liveRegion text',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);
    final feedback = _RecordingFeedback();
    final gate = Completer<HomeConfirmation>();
    var confirmCalls = 0;

    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(
            id: 1,
            name: 'Metformin',
            intakeTime: '08:00:00',
            quantity: '1',
            strength: '500mg'),
      ]),
      (_, __) {
        confirmCalls++;
        return gate.future;
      },
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();

    await tester.pumpWidget(
      _wrapHome(
        simpleMode: simpleMode,
        schedule: schedule,
        feedback: feedback,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    final confirmBtn = find.byKey(const Key('simple-mode-confirm-button'));
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pump();
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pump();

    expect(confirmCalls, 1);

    gate.complete(HomeConfirmation.pending);
    await tester.pumpAndSettle();

    expect(feedback.successCount, 1);
    expect(
        find.byKey(const Key('simple-mode-feedback-banner')), findsOneWidget);
    expect(find.textContaining('Đang chờ đồng bộ'), findsWidgets);
  });

  testWidgets('TC-SM-10: confirm failure shows error and allows retry',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);
    final feedback = _RecordingFeedback();

    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(id: 1, name: 'Metformin', intakeTime: '08:00:00'),
      ]),
      (_, __) async => HomeConfirmation.failed,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();

    await tester.pumpWidget(
      _wrapHome(
        simpleMode: simpleMode,
        schedule: schedule,
        feedback: feedback,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.tap(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.pumpAndSettle();

    expect(feedback.errorCount, 1);
    expect(find.text('Chưa ghi nhận được liều. Hãy thử lại.'), findsOneWidget);
    final btn = tester.widget<SimpleModeActionButton>(
      find.byKey(const Key('simple-mode-confirm-button')),
    );
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('TC-SM-11: outside QD-01 window disables confirm button',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);

    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(id: 1, name: 'Losartan', intakeTime: '20:00:00'),
      ]),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();

    await tester.pumpWidget(
      _wrapHome(simpleMode: simpleMode, schedule: schedule, clock: () => now),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chưa đến giờ uống'), findsOneWidget);
    final btn = tester.widget<SimpleModeActionButton>(
      find.byKey(const Key('simple-mode-confirm-button')),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('TC-SM-12: empty, all-done, and error states render cleanly',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);

    // Empty schedule
    final emptySchedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource(const []),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(emptySchedule.dispose);
    await emptySchedule.load();

    await tester.pumpWidget(
      _wrapHome(
          simpleMode: simpleMode, schedule: emptySchedule, clock: () => now),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch uống thuốc'), findsOneWidget);

    // All done
    final doneSchedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource(const []),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(doneSchedule.dispose);
    doneSchedule.day = DateHistoryGroup(
      DateTime.utc(2026, 11, 30),
      const AdherenceSummary(
        total: 1,
        taken: 1,
        late: 0,
        missed: 0,
        pending: 0,
        counted: 1,
        rate: 1.0,
      ),
      [
        HistoryDose(
          medicationId: 1,
          medicationName: 'Metformin',
          scheduleId: 1,
          scheduledAt: now,
          takenAt: now,
          status: HistoryDoseStatus.taken,
          statusSource: 'test',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapHome(
          simpleMode: simpleMode, schedule: doneSchedule, clock: () => now),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã uống hết thuốc hôm nay'), findsOneWidget);

    // Failed load & no local schedules
    final failedSchedule = HomeScheduleController(
      _FakeHistoryRepo(shouldFail: true),
      _FakeScheduleSource(const []),
      (_, __) async => HomeConfirmation.failed,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(failedSchedule.dispose);
    await failedSchedule.load();

    await tester.pumpWidget(
      _wrapHome(
          simpleMode: simpleMode, schedule: failedSchedule, clock: () => now),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tải được lịch uống thuốc'), findsOneWidget);
    expect(find.byKey(const Key('simple-mode-retry-button')), findsOneWidget);
  });

  testWidgets('TC-SM-13: exit sheet requires confirmation', (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);
    expect(simpleMode.enabled, isTrue);

    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource(const []),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();

    await tester.pumpWidget(
      _wrapHome(simpleMode: simpleMode, schedule: schedule, clock: () => now),
    );
    await tester.pumpAndSettle();

    final exitFinder = find.byKey(const Key('simple-mode-exit-button'));
    expect(exitFinder, findsOneWidget);
    final exitSize = tester.getSize(exitFinder);
    expect(exitSize.width, greaterThanOrEqualTo(48.0));
    expect(exitSize.height, greaterThanOrEqualTo(48.0));

    await tester.tap(exitFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giữ chế độ đơn giản'));
    await tester.pumpAndSettle();
    expect(simpleMode.enabled, isTrue);

    await tester.tap(exitFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('simple-mode-exit-confirm')));
    await tester.pumpAndSettle();
    expect(simpleMode.enabled, isFalse);
  });

  testWidgets(
      'TC-SM-14: zero overflow, >=18sp text, >=7:1 contrast, >=48dp touch targets at 320x640 @ 2.0x',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);

    final schedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(
          id: 1,
          name: 'Metformin Hydrochloride 500mg viên nén bao phim',
          intakeTime: '08:00:00',
          quantity: '2',
          strength: '500mg',
        ),
      ]),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(schedule.dispose);
    await schedule.load();

    for (final viewport in const [Size(320, 640), Size(375, 812)]) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapHome(
            simpleMode: simpleMode,
            schedule: schedule,
            clock: () => now,
            viewport: viewport,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final confirmSize = tester.getSize(
          find.byKey(const Key('simple-mode-confirm-button')),
        );
        expect(confirmSize.width, greaterThanOrEqualTo(48.0));
        expect(confirmSize.height, greaterThanOrEqualTo(48.0));

        final exit = find.byKey(const Key('simple-mode-exit-button'));
        final banner = tester.getRect(find.byType(LivingBanner));
        final exitRect = tester.getRect(exit);
        final progress = tester.getRect(
          find.byKey(const Key('simple-mode-dose-progress')),
        );
        final bell = tester.getRect(
          find.byKey(const Key('home-notification-bell')),
        );
        for (final control in [exitRect, progress]) {
          expect(control.top, greaterThanOrEqualTo(banner.top));
          expect(control.bottom, lessThanOrEqualTo(banner.bottom));
          expect(control.overlaps(bell), isFalse);
        }
        final exitSize = tester.getSize(exit);
        expect(exitSize.width, greaterThanOrEqualTo(48.0));
        expect(exitSize.height, greaterThanOrEqualTo(48.0));

        // Verify primary rendered Text widgets use >= 18sp and >= 7:1 contrast
        final homeScaffold =
            tester.widget<Scaffold>(find.byType(Scaffold).first);
        final canvasBg =
            homeScaffold.backgroundColor ?? SimpleModeColors.canvas;
        for (final label in const [
          '08:00',
          'Metformin Hydrochloride 500mg viên nén bao phim',
        ]) {
          final text = tester.widget<Text>(find.text(label));
          final fontSize = text.style?.fontSize ?? 0;
          expect(fontSize, greaterThanOrEqualTo(18.0),
              reason: '$label fontSize < 18sp');
          final fg = text.style?.color ?? SimpleModeColors.ink;
          expect(
            WcagContrast.contrastRatio(fg, canvasBg),
            greaterThanOrEqualTo(7.0),
            reason: '$label contrast < 7:1',
          );
        }

        // Verify SimpleModeActionButton contrast >= 7:1
        final actionBtn = tester.widget<SimpleModeActionButton>(
          find.byKey(const Key('simple-mode-confirm-button')),
        );
        expect(
          WcagContrast.contrastRatio(
            actionBtn.foregroundColor,
            actionBtn.backgroundColor,
          ),
          greaterThanOrEqualTo(7.0),
        );

        // Verify ProfileSettingsScreen zero overflow & >= 48dp touch targets
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: viewport,
              textScaler: TextScaler.linear(scale),
            ),
            child: SimpleModeScope(
              controller: simpleMode,
              child: MaterialApp(
                theme: buildSimpleModeTheme(),
                home: const ProfileSettingsScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final rowSize = tester.getSize(
          find.byKey(const Key('settings-simple-mode')),
        );
        expect(rowSize.width, greaterThanOrEqualTo(48.0));
        expect(rowSize.height, greaterThanOrEqualTo(48.0));

        final switchSize = tester.getSize(
          find.byKey(const Key('settings-simple-mode-switch')),
        );
        expect(switchSize.width, greaterThanOrEqualTo(48.0));
        expect(switchSize.height, greaterThanOrEqualTo(48.0));
      }
    }

    // SimpleModeReminderScreen overflow, fontSize >= 18sp, contrast >= 7:1 at 320x640 @ 2.0x
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2.0),
        ),
        child: MaterialApp(
          theme: buildSimpleModeTheme(),
          home: SimpleModeReminderScreen(
            arguments: DoseReminderRouteArguments(
              group: DoseReminderGroup([
                DoseReminderItem(
                  medicationScheduleId: 1,
                  scheduledAt: now,
                  medicationName: 'Losartan Potassium 50mg',
                  dosageText: '1 viên · 50mg',
                  instruction: 'Sau ăn',
                ),
              ]),
              outbox: _FakeOutbox(),
              scheduler: _FakeScheduler(),
              clock: () => now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final reminderBtnSize = tester.getSize(
      find.byKey(const Key('simple-mode-reminder-confirm')),
    );
    expect(reminderBtnSize.width, greaterThanOrEqualTo(48.0));
    expect(reminderBtnSize.height, greaterThanOrEqualTo(48.0));

    final medText = tester.widget<Text>(find.text('Losartan Potassium 50mg'));
    expect(medText.style?.fontSize ?? 0, greaterThanOrEqualTo(18.0));
    expect(
      WcagContrast.contrastRatio(
        medText.style?.color ?? SimpleModeColors.ink,
        SimpleModeColors.surface,
      ),
      greaterThanOrEqualTo(7.0),
    );
  });

  testWidgets(
      'TC-SM-24b: SimpleModeScope.read returns controller without subscribing',
      (tester) async {
    final controller = await _activeController();
    addTearDown(controller.dispose);
    late SimpleModeController readController;

    await tester.pumpWidget(
      SimpleModeScope(
        controller: controller,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              readController = SimpleModeScope.read(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(identical(readController, controller), isTrue);
  });

  testWidgets(
      'TC-SM-25: synced confirm, retry recovery, and offline outbox failure',
      (tester) async {
    final simpleMode = await _activeController();
    addTearDown(simpleMode.dispose);
    final feedback = _RecordingFeedback();

    // 1) Synced confirm shows immediate 'Đã ghi nhận đã uống!'
    final syncedSchedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _FakeScheduleSource([
        _schedule(id: 1, name: 'Amlodipine', intakeTime: '08:00:00'),
      ]),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(syncedSchedule.dispose);
    await syncedSchedule.load();

    await tester.pumpWidget(
      _wrapHome(
        simpleMode: simpleMode,
        schedule: syncedSchedule,
        feedback: feedback,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.tap(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.pumpAndSettle();
    expect(feedback.successCount, 1);
    expect(find.text('Đã ghi nhận đã uống!'), findsOneWidget);

    // 2) Failed remote load + retry button
    var shouldFail = true;
    final retrySchedule = HomeScheduleController(
      _FakeHistoryRepo(),
      _SwitchableScheduleSource(
        () => shouldFail
            ? throw Exception('network')
            : [_schedule(id: 2, name: 'Vitamin D', intakeTime: '08:00:00')],
      ),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(retrySchedule.dispose);
    await retrySchedule.load();

    await tester.pumpWidget(
      _wrapHome(
        simpleMode: simpleMode,
        schedule: retrySchedule,
        feedback: feedback,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simple-mode-retry-button')), findsOneWidget);

    shouldFail = false;
    await tester
        .ensureVisible(find.byKey(const Key('simple-mode-retry-button')));
    await tester.tap(find.byKey(const Key('simple-mode-retry-button')));
    await tester.pumpAndSettle();
    expect(find.text('Vitamin D'), findsOneWidget);

    // 3) Offline outbox enqueue failure triggers confirmError + retry banner
    final offlineStore = _SimpleLocalStore([
      _schedule(id: 3, name: 'Losartan Offline', intakeTime: '08:00:00'),
    ]);
    final offlineAuth = AuthController(
      InMemoryAuthRepository(
        initialSession: AuthSession(
          userId: 'p1',
          accessToken: 'tok',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
          profileComplete: true,
        ),
        simulatedDelay: Duration.zero,
      ),
    );
    addTearDown(offlineAuth.dispose);
    await offlineAuth.initSession();

    final failedSchedule = HomeScheduleController(
      _FakeHistoryRepo(shouldFail: true),
      _SwitchableScheduleSource(() => throw Exception('offline')),
      (_, __) async => HomeConfirmation.synced,
      clock: () => now,
    )..setAccess('p1', true);
    addTearDown(failedSchedule.dispose);
    await failedSchedule.load();

    await tester.pumpWidget(
      AuthScope(
        controller: offlineAuth,
        child: HomeScheduleScope(
          controller: failedSchedule,
          child: SimpleModeScope(
            controller: simpleMode,
            child: MaterialApp(
              theme: buildSimpleModeTheme(),
              home: SimpleModeHomeScreen(
                key: const Key('offline-error-home'),
                localMedicationStore: offlineStore,
                doseOutbox: _ThrowingOutbox(),
                reminderScheduler: _FakeScheduler(),
                feedback: feedback,
                clock: () => now,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Losartan Offline'), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.tap(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.pumpAndSettle();
    expect(feedback.errorCount, 1);
    expect(find.text('Chưa ghi nhận được liều. Hãy thử lại.'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-26: SimpleModeReminderScreen multi-item group, error & close',
      (tester) async {
    final feedback = _RecordingFeedback();
    final outbox = _FakeOutbox();
    DoseReminderResult? popped;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimpleModeTheme(),
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<DoseReminderResult>(
                MaterialPageRoute(
                  builder: (_) => SimpleModeReminderScreen(
                    feedback: feedback,
                    arguments: DoseReminderRouteArguments(
                      sender: 'Lan',
                      group: DoseReminderGroup([
                        DoseReminderItem(
                          medicationScheduleId: 1,
                          scheduledAt: now,
                          medicationName: 'Losartan 50mg',
                          dosageText: '1 viên',
                          instruction: 'Sau ăn',
                        ),
                        DoseReminderItem(
                          medicationScheduleId: 2,
                          scheduledAt: now,
                          medicationName: 'Metformin 500mg',
                          dosageText: '1 viên',
                          instruction: 'Sau ăn',
                        ),
                      ]),
                      outbox: outbox,
                      scheduler: _FakeScheduler(),
                      clock: () => now,
                    ),
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Lan nhắc bạn uống thuốc'), findsOneWidget);
    expect(find.text('+1 thuốc khác cùng giờ'), findsOneWidget);
    expect(find.text('Đã uống cả 2 thuốc'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simple-mode-reminder-confirm')));
    await tester.pumpAndSettle();
    expect(outbox.enqueuedIds, [1, 2]);
    expect(feedback.successCount, 1);

    await tester.tap(find.byKey(const Key('simple-mode-reminder-close')));
    await tester.pumpAndSettle();
    expect(popped, DoseReminderResult.confirmed);

    // Failure case shows error feedback & triggers confirmError
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimpleModeTheme(),
        home: SimpleModeReminderScreen(
          feedback: feedback,
          arguments: DoseReminderRouteArguments(
            group: DoseReminderGroup([
              DoseReminderItem(
                medicationScheduleId: 1,
                scheduledAt: now,
                medicationName: 'Losartan 50mg',
                dosageText: '1 viên',
                instruction: 'Sau ăn',
              ),
            ]),
            outbox: _ThrowingOutbox(),
            scheduler: _FakeScheduler(),
            clock: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('simple-mode-reminder-confirm')));
    await tester.pumpAndSettle();
    expect(feedback.errorCount, 1);
    expect(
        find.byKey(const Key('simple-mode-reminder-feedback')), findsOneWidget);
  });
}

class _SwitchableScheduleSource implements ScheduleRemoteDataSource {
  _SwitchableScheduleSource(this.loader);

  final List<LocalMedicationSchedule> Function() loader;

  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules({
    required String patientId,
  }) async =>
      loader();
}

class _ThrowingOutbox implements DoseOutbox {
  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async =>
      throw Exception('db write failed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SimpleLocalStore implements LocalMedicationStore {
  _SimpleLocalStore(this.items);

  final List<LocalMedicationSchedule> items;

  @override
  Future<List<LocalMedicationSchedule>> getActiveSchedules({
    String? patientId,
  }) async =>
      items;

  @override
  Future<bool> hasDoseLog({
    required int medicationScheduleId,
    required DateTime scheduledAt,
  }) async =>
      false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
