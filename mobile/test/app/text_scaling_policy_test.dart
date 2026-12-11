import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/app/reminder_launch_app.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/reminder/lockscreen_privacy_gate_test.dart'
    show MockKeyguardPlatform;
import '../features/reminder/notification_navigation_flow_test.dart'
    show FakeTestDoseOutbox, FakeTestReminderScheduler;

const _systemScales = [0.85, 1.0, 1.5, 2.0];

void _useSystemScale(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  // AC5: chữ của app không đổi theo cỡ chữ hệ thống.
  for (final scale in _systemScales) {
    testWidgets('DrugTimeApp không phóng chữ khi hệ thống đặt x$scale',
        (tester) async {
      _useSystemScale(tester, scale);
      await tester.pumpWidget(DrugTimeApp(
        authController: AuthController(InMemoryAuthRepository(
          initialSession: AuthSession(
            userId: 'u-1',
            accessToken: 't',
            expiresAt: DateTime.now().add(const Duration(days: 10)),
            profileComplete: true,
          ),
          simulatedDelay: Duration.zero,
        )),
        medicationRepository: InMemoryMedicationRepository(),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
      expect(MediaQuery.textScalerOf(tester.element(find.byType(AppShell))),
          TextScaler.noScaling);
    });

    testWidgets('ReminderLaunchApp không phóng chữ khi hệ thống đặt x$scale',
        (tester) async {
      _useSystemScale(tester, scale);
      await tester.pumpWidget(ReminderLaunchApp(
        arguments: DoseReminderRouteArguments(
          group: DoseReminderGroup([
            DoseReminderItem(
              medicationScheduleId: 1,
              scheduledAt: DateTime.utc(2026, 12, 3, 1),
              medicationName: 'Amlodipine',
              dosageText: '1 viên',
              instruction: 'Sau ăn',
            ),
          ]),
          outbox: FakeTestDoseOutbox(),
          scheduler: FakeTestReminderScheduler(),
          clock: () => DateTime.utc(2026, 12, 3, 1),
          keyguardPlatform: MockKeyguardPlatform()..isLocked = true,
          initialLocked: true,
        ),
        simpleMode: false,
        onDone: (_) async {},
      ));
      await tester.pump();
      expect(MediaQuery.textScalerOf(tester.element(find.byType(Scaffold))),
          TextScaler.noScaling);
    });
  }
}
