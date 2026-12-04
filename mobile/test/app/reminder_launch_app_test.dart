import 'package:drugtime_mobile/app/reminder_launch_app.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:drugtime_mobile/features/reminder/presentation/widgets/lockscreen_privacy_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/reminder/lockscreen_privacy_gate_test.dart'
    show MockKeyguardPlatform;
import '../features/reminder/notification_navigation_flow_test.dart'
    show FakeTestDoseOutbox, FakeTestReminderScheduler;

final _at = DateTime.utc(2026, 12, 3, 1);

DoseReminderRouteArguments _args(MockKeyguardPlatform keyguard,
        FakeTestDoseOutbox outbox) =>
    DoseReminderRouteArguments(
      group: DoseReminderGroup([
        DoseReminderItem(
          medicationScheduleId: 1,
          scheduledAt: _at,
          medicationName: 'Amlodipine',
          dosageText: '1 viên',
          instruction: 'Sau ăn',
        ),
      ]),
      outbox: outbox,
      scheduler: FakeTestReminderScheduler(),
      clock: () => _at,
      keyguardPlatform: keyguard,
      initialLocked: true,
    );

void main() {
  testWidgets('opens straight on the reminder and reports the confirm result',
      (tester) async {
    final keyguard = MockKeyguardPlatform()..isLocked = true;
    final outbox = FakeTestDoseOutbox();
    final results = <DoseReminderResult?>[];
    await tester.pumpWidget(ReminderLaunchApp(
      arguments: _args(keyguard, outbox),
      simpleMode: false,
      onDone: (result) async => results.add(result),
    ));
    await tester.pump();

    expect(find.byType(LockscreenPrivacyGate), findsOneWidget);
    expect(find.textContaining('Amlodipine'), findsNothing);

    await tester.tap(find.byKey(const Key('lockscreen_taken_button')));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(outbox.enqueued.single['medicationScheduleId'], 1);
    expect(results, [DoseReminderResult.confirmed]);
  });

  testWidgets('system back closes the reminder with no result', (tester) async {
    final results = <DoseReminderResult?>[];
    await tester.pumpWidget(ReminderLaunchApp(
      arguments: _args(MockKeyguardPlatform()..isLocked = true,
          FakeTestDoseOutbox()),
      simpleMode: false,
      onDone: (result) async => results.add(result),
    ));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(results, [null]);
  });
}
