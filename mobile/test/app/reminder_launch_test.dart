import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/notification_service.dart';
import 'package:drugtime_mobile/core/notification/reminder_notification_scheduler.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/consent/presentation/widgets/consent_gate.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/reminder/presentation/screens/dose_reminder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import '../features/reminder/notification_navigation_flow_test.dart'
    show
        FakeTestDoseOutbox,
        FakeTestKeyguardPlatform,
        FakeTestLocalMedicationStore,
        FakeTestReminderScheduler,
        MockNavigationNotificationPlatform;

LocalMedicationSchedule _schedule(int id, String name) =>
    LocalMedicationSchedule(
      id: id,
      patientUserId: 'test-user',
      userMedicationId: id,
      medicationId: id,
      medicationName: name,
      strengthText: '50mg',
      dosageForm: 'Sau ăn',
      quantityPerDose: '1',
      dosesPerDay: 1,
      intakeTime: '20:00',
      daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
      reminderEnabled: true,
      effectiveFrom: DateTime.utc(2026, 1, 1),
      serverSyncedAt: DateTime.utc(2026, 1, 1),
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final scheduledAt = DateTime.utc(2026, 10, 8, 13); // 20:00 giờ Việt Nam

  AuthController signedIn() => AuthController(InMemoryAuthRepository(
        initialSession: AuthSession(
          accessToken: 'test-token',
          userId: 'test-user',
          expiresAt: DateTime.now().add(const Duration(days: 30)),
          profileComplete: true,
        ),
        simulatedDelay: Duration.zero,
      ));

  Future<NotificationService> launchedFrom({String? actionId}) async {
    final platform = MockNavigationNotificationPlatform()
      ..launchDetails = NotificationAppLaunchDetails(
        true,
        notificationResponse: NotificationResponse(
          notificationResponseType: actionId == null
              ? NotificationResponseType.selectedNotification
              : NotificationResponseType.selectedNotificationAction,
          actionId: actionId,
          payload: NotificationPayload(
            medicationScheduleId: 1,
            scheduledAt: scheduledAt,
          ).serialize(),
        ),
      );
    final service = NotificationService(platform: platform);
    await service.init();
    return service;
  }

  Widget app(
    AuthController auth,
    NotificationService service, {
    FakeTestDoseOutbox? outbox,
  }) =>
      DrugTimeApp(
        authController: auth,
        consentRepository: InMemoryConsentRepository(),
        medicationRepository: InMemoryMedicationRepository(),
        localMedicationStore: FakeTestLocalMedicationStore()
          ..schedules[1] = _schedule(1, 'Amlodipine'),
        doseOutbox: outbox ?? FakeTestDoseOutbox(),
        reminderScheduler: FakeTestReminderScheduler(),
        keyguardPlatform: FakeTestKeyguardPlatform(),
        notificationService: service,
      );

  testWidgets('cold start from reminder shows reminder as first visible route',
      (tester) async {
    final auth = signedIn();
    addTearDown(auth.dispose);
    final service = await launchedFrom();

    await tester.pumpWidget(app(auth, service));
    // Không khung hình nào hiện Trang chủ (route bọc ConsentGate) mà chưa có màn nhắc.
    for (var frame = 0; frame < 60; frame++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 16));
      if (find.byType(ConsentGate).evaluate().isNotEmpty) {
        expect(find.byType(DoseReminderScreen), findsOneWidget,
            reason: 'Trang chủ hiện trước màn nhắc ở khung hình $frame');
      }
    }
    await tester.pumpAndSettle();
    expect(find.byType(DoseReminderScreen), findsOneWidget);
    expect(find.text('Amlodipine'), findsOneWidget);
  });

  testWidgets('take_dose action on cold start does not open reminder',
      (tester) async {
    final auth = signedIn();
    addTearDown(auth.dispose);
    final outbox = FakeTestDoseOutbox();

    await tester.pumpWidget(app(
      auth,
      await launchedFrom(
          actionId: ReminderNotificationScheduler.actionTakeDose),
      outbox: outbox,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(DoseReminderScreen), findsNothing);
    expect(outbox.enqueued, hasLength(1));
  });

  testWidgets('signed out cold start ignores reminder payload', (tester) async {
    final auth = AuthController(InMemoryAuthRepository(
      simulatedDelay: Duration.zero,
    ));
    addTearDown(auth.dispose);
    await tester.pumpWidget(app(auth, await launchedFrom()));
    await tester.pumpAndSettle();

    expect(find.byType(DoseReminderScreen), findsNothing);
  });

  testWidgets('warm tap shows reminder without transition or spinner',
      (tester) async {
    final auth = signedIn();
    addTearDown(auth.dispose);
    final platform = MockNavigationNotificationPlatform();
    final service = NotificationService(platform: platform);
    await service.init();

    await tester.pumpWidget(app(auth, service));
    await tester.pumpAndSettle();
    expect(find.byType(DoseReminderScreen), findsNothing);

    platform.onResponseCallback!(NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: NotificationPayload(
        medicationScheduleId: 1,
        scheduledAt: scheduledAt,
      ).serialize(),
    ));
    // Chờ đọc store giả và đặt route, rồi đúng một khung hình.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump();

    expect(find.byType(DoseReminderScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
