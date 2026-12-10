import 'dart:async';

import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/app/theme/simple_mode_theme.dart';
import 'package:drugtime_mobile/core/contracts/dose_outbox.dart';
import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/notification_service.dart';
import 'package:drugtime_mobile/core/notification/reminder_notification_scheduler.dart';
import 'package:drugtime_mobile/core/notification/reminder_scheduler.dart';
import 'package:drugtime_mobile/core/platform/keyguard_service.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_medication_store.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/repositories/adherence_history_repository.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/screens/login_mobile_screen.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/family_link/data/sources/invite_link_source.dart';
import 'package:drugtime_mobile/features/family_link/presentation/screens/enter_link_code_screen.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/family_link/presentation/screens/family_tab_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/personal_profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/widgets/profile_notices.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_settings_screen.dart';
import 'package:drugtime_mobile/features/reminder/presentation/screens/dose_reminder_screen.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:drugtime_mobile/features/simple_mode/data/simple_mode_store.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_home_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_reminder_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/widgets/simple_mode_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class _FakeNotificationPlatform extends NotificationPlatform {
  DidReceiveNotificationResponseCallback? onResponse;
  NotificationAppLaunchDetails? launchDetails;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async {
    onResponse = onDidReceiveNotificationResponse;
    return true;
  }

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel channel,
  ) async {}

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    required UILocalNotificationDateInterpretation
        uiLocalNotificationDateInterpretation,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {}

  @override
  Future<void> cancel(int id, {String? tag}) async {}

  @override
  Future<List<PendingNotificationRequest>>
      pendingNotificationRequests() async => [];

  @override
  Future<NotificationAppLaunchDetails?>
      getNotificationAppLaunchDetails() async => launchDetails;
}

class _FakeLocalStore implements LocalMedicationStore {
  final Map<int, LocalMedicationSchedule> schedules = {};
  final Set<String> logged = {};

  @override
  Future<LocalMedicationSchedule?> getScheduleById(int scheduleId) async =>
      schedules[scheduleId];

  @override
  Future<List<LocalMedicationSchedule>> getActiveSchedules({
    String? patientId,
  }) async =>
      schedules.values
          .where((s) =>
              (patientId == null || s.patientUserId == patientId) &&
              s.reminderEnabled)
          .toList();

  @override
  Future<bool> hasDoseLog({
    required int medicationScheduleId,
    required DateTime scheduledAt,
  }) async =>
      logged.contains(
        '$medicationScheduleId:${scheduledAt.toUtc().toIso8601String()}',
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOutbox implements DoseOutbox {
  final List<(int scheduleId, DateTime scheduledAt)> enqueued = [];
  final StreamController<DoseLogSyncState?> _status =
      StreamController<DoseLogSyncState?>.broadcast();

  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async {
    enqueued.add((medicationScheduleId, scheduledAt));
    return LocalDoseLog(
      clientUuid: 'uuid-${enqueued.length}',
      medicationScheduleId: medicationScheduleId,
      scheduledAt: scheduledAt,
      takenAt: takenAt,
      status: DoseLogStatus.taken,
      syncState: DoseLogSyncState.pendingUpload,
      localUpdatedAt: takenAt,
    );
  }

  @override
  Stream<DoseLogSyncState?> watchStatus(String clientUuid) async* {
    yield DoseLogSyncState.pendingUpload;
  }

  @override
  Future<void> dispose() async => _status.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeScheduler implements ReminderScheduler {
  final List<int> cancelled = [];

  @override
  Future<void> cancelAllForSchedule(int scheduleId) async {}

  @override
  Future<void> cancelOccurrence({
    int? scheduleId,
    int? medicationScheduleId,
    required DateTime scheduledAt,
  }) async {
    final id = scheduleId ?? medicationScheduleId;
    if (id != null) cancelled.add(id);
  }

  @override
  Future<void> snooze({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime remindAt,
  }) async {}
}

class _FakeKeyguard implements KeyguardPlatform {
  bool locked = false;

  @override
  Future<bool> isKeyguardLocked() async => locked;

  @override
  Future<bool> requestDismissKeyguard() async => !locked;

  @override
  Future<void> moveTaskToBack() async {}
}

class _FakeInviteLinkSource implements InviteLinkSource {
  final controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get links => controller.stream;
}

class _RecordingFeedback implements SimpleModeFeedback {
  int success = 0;
  int error = 0;

  @override
  Future<void> confirmSuccess() async => success++;

  @override
  Future<void> confirmError() async => error++;
}

class _FailingHistory implements AdherenceHistoryRepository {
  @override
  Future<AdherenceHistory> fetch({
    required DateTime from,
    required DateTime to,
    required HistoryMode mode,
  }) async =>
      throw Exception('offline');
}

class _EmptyScheduleSource implements ScheduleRemoteDataSource {
  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules({
    required String patientId,
  }) async =>
      const [];
}

LocalMedicationSchedule _schedule({
  int id = 1,
  String name = 'Losartan 50mg',
  String intakeTime = '08:00:00',
  String patientId = 'u-1',
}) =>
    LocalMedicationSchedule(
      id: id,
      patientUserId: patientId,
      userMedicationId: id * 10,
      medicationId: id * 100,
      medicationName: name,
      strengthText: '50mg',
      dosageForm: 'Trước ăn',
      quantityPerDose: '1',
      dosesPerDay: 1,
      intakeTime: intakeTime,
      daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
      reminderEnabled: true,
      effectiveFrom: DateTime.utc(2026, 1, 1),
      serverSyncedAt: DateTime.utc(2026, 1, 1),
    );

AuthController _authController({String userId = 'u-1', bool signedIn = true}) {
  return AuthController(
    InMemoryAuthRepository(
      initialSession: signedIn
          ? AuthSession(
              userId: userId,
              accessToken: 'tok-$userId',
              expiresAt: DateTime.now().add(const Duration(days: 10)),
              profileComplete: true,
            )
          : null,
      simulatedDelay: Duration.zero,
    ),
  );
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  testWidgets(
      'TC-SM-15: ProfileSettingsScreen toggles Simple Mode locally with zero API calls',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    await controller.load();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      SimpleModeScope(
        controller: controller,
        child: const MaterialApp(home: ProfileSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final switchFinder = find.byKey(const Key('settings-simple-mode-switch'));
    expect(switchFinder, findsOneWidget);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(controller.enabled, isTrue);
    expect(tester.widget<Switch>(switchFinder).value, isTrue);
    expect(
      await SharedPreferencesSimpleModeStore().readEnabled(),
      isTrue,
    );
  });

  testWidgets(
      'TC-SM-16: DrugTimeApp switches theme & AppShell to SimpleModeHomeScreen and back',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        medicationRepository: InMemoryMedicationRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byWidgetPredicate(
      (w) => w is NavigationDestination && w.label == 'Hồ sơ',
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings-simple-mode-switch')));
    await tester.pumpAndSettle();
    expect(simpleMode.enabled, isTrue);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(SimpleModeHomeScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final navigation = find.byKey(const Key('simple-mode-navigation'));
    expect(navigation, findsOneWidget);
    for (final icon in const [
      LucideIcons.house,
      LucideIcons.pill,
      LucideIcons.calendarClock,
      LucideIcons.userRound,
    ]) {
      expect(find.descendant(of: navigation, matching: find.byIcon(icon)),
          findsOneWidget);
    }

    final profileTab =
        find.descendant(of: navigation, matching: find.text('Hồ sơ'));
    expect(find.descendant(of: navigation, matching: find.text('Người thân')),
        findsNothing);

    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final label in ['Hôm nay', 'Thuốc', 'Lịch', 'Hồ sơ']) {
      final text = find.descendant(of: navigation, matching: find.text(label));
      expect(
          tester.widget<Text>(text).style?.fontSize, greaterThanOrEqualTo(18));
      expect(text.hitTestable(), findsOneWidget);
    }

    await tester.tap(profileTab);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    final profileScreen = find.byType(ProfileScreen);
    expect(tester.widget<ProfileScreen>(profileScreen).simpleMode, isTrue);
    expect(
        tester
            .widgetList<Scaffold>(
              find.ancestor(of: profileScreen, matching: find.byType(Scaffold)),
            )
            .first
            .backgroundColor,
        isNull);
    final selection = find.ancestor(
      of: profileTab,
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(selection, findsOneWidget);
    final personal = find.byKey(const Key('personal-profile-tile'));
    await tester.ensureVisible(personal);
    await tester.pumpAndSettle();
    await tester.tap(personal);
    await tester.pumpAndSettle();
    expect(find.byType(PersonalProfileScreen), findsOneWidget);
    expect(
        tester.widget<ProfileNotices>(find.byType(ProfileNotices)).simpleMode,
        isTrue);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSettingsScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final homeTab =
        find.descendant(of: navigation, matching: find.text('Hôm nay'));
    await tester.tap(homeTab);
    await tester.pumpAndSettle();
    final familyShortcut = find.descendant(
      of: find.byType(SimpleModeHomeScreen),
      matching: find.text('Người thân'),
    );
    await tester.ensureVisible(familyShortcut);
    await tester.tap(familyShortcut);
    await tester.pumpAndSettle();
    expect(find.byType(FamilyTabScreen), findsOneWidget);
    await tester.tap(homeTab);
    tester.view.physicalSize = const Size(375, 812);
    await tester.pumpAndSettle();

    final theme = Theme.of(tester.element(find.byType(SimpleModeHomeScreen)));
    expect(theme.scaffoldBackgroundColor, SimpleModeColors.canvas);

    await tester.tap(find.byKey(const Key('simple-mode-exit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('simple-mode-exit-confirm')));
    await tester.pumpAndSettle();

    expect(simpleMode.enabled, isFalse);
    expect(find.byType(SimpleModeHomeScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets(
      'TC-SM-17: cold restart and sign-out / sign-in preserve Simple Mode on same device',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSimpleModeStore.storageKey: true,
    });
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController(userId: 'user-A');
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        medicationRepository: InMemoryMedicationRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(simpleMode.enabled, isTrue);
    expect(find.byType(SimpleModeHomeScreen), findsOneWidget);

    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(LoginMobileScreen), findsOneWidget);
    expect(simpleMode.enabled, isTrue);

    // Sign in as a different user on the same device
    await auth.requestOtp('0901234567');
    await auth.verifyOtp(token: '123456');
    await tester.pumpAndSettle();

    expect(simpleMode.enabled, isTrue);
    expect(find.byType(SimpleModeHomeScreen), findsOneWidget);
  });

  testWidgets(
      'TC-SM-18: notification tap opens SimpleModeReminderScreen & confirms into DoseOutbox in <= 2 taps',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSimpleModeStore.storageKey: true,
    });
    final now = DateTime.utc(2026, 11, 30, 1, 0);
    final platform = _FakeNotificationPlatform();
    final service = NotificationService(platform: platform);
    await service.init();

    final store = _FakeLocalStore()
      ..schedules[1] = _schedule(id: 1, name: 'Losartan 50mg');
    final outbox = _FakeOutbox();
    final scheduler = _FakeScheduler();
    final feedback = _RecordingFeedback();
    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        simpleModeFeedback: feedback,
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(),
        localMedicationStore: store,
        doseOutbox: outbox,
        reminderScheduler: scheduler,
        keyguardPlatform: _FakeKeyguard(),
        notificationService: service,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    platform.onResponse?.call(
      NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: NotificationPayload(
          medicationScheduleId: 1,
          scheduledAt: now,
        ).serialize(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SimpleModeReminderScreen), findsOneWidget);
    expect(find.byType(DoseReminderScreen), findsNothing);
    expect(find.text('Losartan 50mg'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simple-mode-reminder-confirm')));
    await tester.pumpAndSettle();

    expect(outbox.enqueued, [(1, now)]);
    expect(scheduler.cancelled, contains(1));
    expect(feedback.success, 1);
    expect(
        find.byKey(const Key('simple-mode-reminder-feedback')), findsOneWidget);
    expect(find.textContaining('Đã ghi nhận'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-19: cold-start notification in Simple Mode buffers payload and respects LockscreenPrivacyGate',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSimpleModeStore.storageKey: true,
    });
    final now = DateTime.utc(2026, 11, 30, 1, 0);
    final platform = _FakeNotificationPlatform()
      ..launchDetails = NotificationAppLaunchDetails(
        true,
        notificationResponse: NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: NotificationPayload(
            medicationScheduleId: 1,
            scheduledAt: now,
          ).serialize(),
        ),
      );
    final service = NotificationService(platform: platform);
    await service.init();

    final store = _FakeLocalStore()
      ..schedules[1] = _schedule(id: 1, name: 'Losartan 50mg');
    final keyguard = _FakeKeyguard()..locked = true;
    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(),
        localMedicationStore: store,
        doseOutbox: _FakeOutbox(),
        reminderScheduler: _FakeScheduler(),
        keyguardPlatform: keyguard,
        notificationService: service,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    // Locked keyguard hides medication name behind LockscreenPrivacyGate
    expect(find.text('Losartan 50mg'), findsNothing);

    keyguard.locked = false;
    // Thẻ che thông tin là chỗ mở khóa; nút "Đã uống" giờ xác nhận ngay trên màn khóa.
    await tester
        .ensureVisible(find.byKey(const Key('lockscreen_unlock_button')));
    await tester.tap(find.byKey(const Key('lockscreen_unlock_button')));
    await tester.pumpAndSettle();

    expect(find.byType(SimpleModeReminderScreen), findsOneWidget);
    expect(find.text('Losartan 50mg'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-20: notification take_dose action confirms in DoseOutbox in Simple Mode',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSimpleModeStore.storageKey: true,
    });
    final now = DateTime.utc(2026, 11, 30, 1, 0);
    final platform = _FakeNotificationPlatform();
    final service = NotificationService(platform: platform);
    await service.init();

    final store = _FakeLocalStore()
      ..schedules[1] = _schedule(id: 1, name: 'Metformin 500mg');
    final outbox = _FakeOutbox();
    final scheduler = _FakeScheduler();
    final feedback = _RecordingFeedback();
    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        simpleModeFeedback: feedback,
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(),
        localMedicationStore: store,
        doseOutbox: outbox,
        reminderScheduler: scheduler,
        keyguardPlatform: _FakeKeyguard(),
        notificationService: service,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    platform.onResponse?.call(
      NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: ReminderNotificationScheduler.actionTakeDose,
        payload: NotificationPayload(
          medicationScheduleId: 1,
          scheduledAt: now,
        ).serialize(),
      ),
    );
    await tester.pumpAndSettle();

    expect(outbox.enqueued, [(1, now)]);
    expect(scheduler.cancelled, contains(1));
    expect(feedback.success, 1);
    expect(find.textContaining('Đã ghi nhận'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-21 & TC-SM-22: deep links drugtime://simple-mode and drugtime://reminder work cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.utc(2026, 11, 30, 1, 0);
    final inviteLinks = _FakeInviteLinkSource();
    addTearDown(inviteLinks.controller.close);
    final store = _FakeLocalStore()
      ..schedules[1] = _schedule(id: 1, name: 'Losartan 50mg');
    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        inviteLinkSource: inviteLinks,
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(),
        localMedicationStore: store,
        doseOutbox: _FakeOutbox(),
        reminderScheduler: _FakeScheduler(),
        keyguardPlatform: _FakeKeyguard(),
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    inviteLinks.controller.add(Uri.parse('drugtime://simple-mode'));
    await tester.pumpAndSettle();

    expect(find.byType(EnterLinkCodeScreen), findsNothing);
    expect(simpleMode.enabled, isTrue);
    expect(find.byType(SimpleModeHomeScreen), findsOneWidget);

    inviteLinks.controller.add(
      Uri.parse(
        'drugtime://reminder?schedule_id=1&scheduled_at=${now.toIso8601String()}',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SimpleModeReminderScreen), findsOneWidget);
    expect(find.text('Losartan 50mg'), findsOneWidget);
  });

  testWidgets(
      'TC-SM-23: offline SimpleModeHomeScreen falls back to LocalMedicationStore and confirms via DoseOutbox',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSimpleModeStore.storageKey: true,
    });
    final now = DateTime.utc(2026, 11, 30, 1, 0); // 08:00 VN
    final store = _FakeLocalStore()
      ..schedules[1] = _schedule(id: 1, name: 'Losartan 50mg');
    final outbox = _FakeOutbox();
    final scheduler = _FakeScheduler();
    final feedback = _RecordingFeedback();
    final simpleMode = SimpleModeController(
      store: SharedPreferencesSimpleModeStore(),
    );
    addTearDown(simpleMode.dispose);
    final auth = _authController();
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        simpleModeController: simpleMode,
        simpleModeFeedback: feedback,
        adherenceHistoryRepository: _FailingHistory(),
        scheduleSource: _EmptyScheduleSource(),
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(seed: []),
        localMedicationStore: store,
        doseOutbox: outbox,
        reminderScheduler: scheduler,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SimpleModeHomeScreen), findsOneWidget);
    expect(find.text('Losartan 50mg'), findsOneWidget);

    await tester
        .ensureVisible(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.tap(find.byKey(const Key('simple-mode-confirm-button')));
    await tester.pumpAndSettle();

    expect(outbox.enqueued, [(1, now)]);
    expect(feedback.success, 1);
    expect(find.textContaining('Đang chờ đồng bộ'), findsWidgets);
  });

  for (final count in [1, 2]) {
    testWidgets('AC5: Simple Mode reminder with $count thuốc closes within 5s',
        (tester) async {
      final at = DateTime.utc(2026, 12, 3, 1);
      final outbox = _FakeOutbox();
      DoseReminderResult? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<DoseReminderResult>(
                MaterialPageRoute(
                  builder: (_) => SimpleModeReminderScreen(
                    feedback: _RecordingFeedback(),
                    arguments: DoseReminderRouteArguments(
                      group: DoseReminderGroup([
                        for (var id = 1; id <= count; id++)
                          DoseReminderItem(
                            medicationScheduleId: id,
                            scheduledAt: at,
                            medicationName: 'Thuốc $id',
                            dosageText: '1 viên',
                            instruction: 'Sau ăn',
                          ),
                      ]),
                      outbox: outbox,
                      scheduler: _FakeScheduler(),
                      clock: () => at,
                    ),
                  ),
                ),
              );
            },
            child: const Text('home'),
          ),
        ),
      ));
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('simple-mode-reminder-confirm')));
      await tester.pump();
      await tester.pump();
      expect(outbox.enqueued, hasLength(count));
      expect(result, isNull);

      await tester.pump(DoseReminderScreen.maxAutoCloseDelay);
      await tester.pumpAndSettle();
      expect(result, DoseReminderResult.confirmed);
      expect(find.byType(SimpleModeReminderScreen), findsNothing);
    });
  }
}
