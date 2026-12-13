import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:drugtime_mobile/core/contracts/dose_outbox.dart';
import 'package:drugtime_mobile/core/notification/reminder_alarm_controller.dart';
import 'package:drugtime_mobile/core/notification/reminder_scheduler.dart';
import 'package:drugtime_mobile/core/notification/reminder_sound.dart';
import 'package:drugtime_mobile/core/platform/keyguard_service.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:drugtime_mobile/features/reminder/presentation/screens/dose_reminder_screen.dart';
import 'package:drugtime_mobile/features/reminder/presentation/widgets/lockscreen_privacy_gate.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_reminder_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/widgets/simple_mode_feedback.dart';

import '../profile/profile_widget_helpers.dart';

class _FakeDoseOutbox implements DoseOutbox {
  final enqueued = <({int scheduleId, DateTime scheduledAt})>[];

  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async {
    enqueued.add((
      scheduleId: medicationScheduleId,
      scheduledAt: scheduledAt,
    ));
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
  Future<List<LocalDoseLog>> getPendingLogs() async => const [];

  @override
  Future<void> markSynced({
    required String clientUuid,
    required int? serverId,
    required DateTime syncedAt,
  }) async {}

  @override
  Future<void> markFailed({
    required String clientUuid,
    required String errorMessage,
  }) async {}

  @override
  Stream<DoseLogSyncState?> watchStatus(String clientUuid) =>
      Stream<DoseLogSyncState?>.value(DoseLogSyncState.pendingUpload);

  @override
  Future<void> dispose() async {}
}

class _FakeReminderScheduler implements ReminderScheduler {
  int cancelCalls = 0;
  int snoozeCalls = 0;

  @override
  Future<void> cancelOccurrence({
    int? scheduleId,
    int? medicationScheduleId,
    required DateTime scheduledAt,
  }) async {
    cancelCalls++;
  }

  @override
  Future<void> cancelAllForSchedule(int scheduleId) async {}

  @override
  Future<void> snooze({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime remindAt,
  }) async {
    snoozeCalls++;
  }
}

class _FakeKeyguardPlatform implements KeyguardPlatform {
  _FakeKeyguardPlatform({this.locked = true});
  bool locked;

  @override
  Future<bool> isKeyguardLocked() async => locked;

  @override
  Future<bool> requestDismissKeyguard() async {
    locked = false;
    return true;
  }

  @override
  Future<void> moveTaskToBack() async {}
}

class _SilentSimpleModeFeedback implements SimpleModeFeedback {
  @override
  Future<void> confirmSuccess() async {}

  @override
  Future<void> confirmError() async {}
}

DoseReminderGroup _sampleGroup() => DoseReminderGroup([
      DoseReminderItem(
        medicationScheduleId: 101,
        scheduledAt: DateTime.utc(2026, 12, 13, 1, 0),
        medicationName: 'Paracetamol 500mg',
        dosageText: '1 viên',
        instruction: 'Uống sau ăn',
      ),
    ]);

void main() {
  DateTime fixedClock() => DateTime.utc(2026, 12, 13, 1, 0);

  testWidgets(
      'AC1/AC2/Q2-A: LockscreenPrivacyGate starts alarm, stops on unlock, and child screen does not restart',
      (tester) async {
    final native = FakeReminderSoundNative();
    final alarm = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.chime,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final keyguard = _FakeKeyguardPlatform(locked: true);
    final args = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      keyguardPlatform: keyguard,
      initialLocked: true,
      alarm: alarm,
    );

    await tester.pumpWidget(MaterialApp(
      home: LockscreenPrivacyGate(
        platform: keyguard,
        clock: fixedClock,
        arguments: args,
        child: DoseReminderScreen(arguments: args),
      ),
    ));
    await tester.pump();

    expect(native.alarmStarts, hasLength(1));
    expect(alarm.isRinging, isTrue);

    await tester.ensureVisible(find.byKey(const Key('lockscreen_unlock_button')));
    await tester.tap(find.byKey(const Key('lockscreen_unlock_button')));
    await tester.pumpAndSettle();

    expect(alarm.isRinging, isFalse);
    expect(native.alarmStops, 1);
    // Màn con đã hiện nhưng không tự khởi động lại chuông.
    expect(find.byType(DoseReminderScreen), findsOneWidget);
    expect(find.text('Paracetamol 500mg'), findsOneWidget);
    expect(native.alarmStarts, hasLength(1));
  });

  testWidgets(
      'AC2: LockscreenPrivacyGate stops alarm immediately when confirming on lockscreen',
      (tester) async {
    final native = FakeReminderSoundNative();
    final alarm = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.urgent,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final keyguard = _FakeKeyguardPlatform(locked: true);
    final args = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      keyguardPlatform: keyguard,
      initialLocked: true,
      alarm: alarm,
    );

    await tester.pumpWidget(MaterialApp(
      home: LockscreenPrivacyGate(
        platform: keyguard,
        clock: fixedClock,
        arguments: args,
        child: DoseReminderScreen(arguments: args),
      ),
    ));
    await tester.pump();
    expect(alarm.isRinging, isTrue);

    await tester.tap(find.byKey(const Key('lockscreen_taken_button')));
    await tester.pump();

    expect(alarm.isRinging, isFalse);
    expect(native.alarmStops, 1);

    // Xả timer ăn mừng để test kết thúc sạch.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'AC2: DoseReminderScreen stops alarm on snooze',
      (tester) async {
    final nativeSnooze = FakeReminderSoundNative();
    final alarmSnooze = ReminderAlarmController(
      native: nativeSnooze,
      soundProvider: () => ReminderSounds.gentle,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final argsSnooze = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      alarm: alarmSnooze,
    );

    await tester.pumpWidget(MaterialApp(
      home: DoseReminderScreen(arguments: argsSnooze),
    ));
    await tester.pump();
    expect(alarmSnooze.isRinging, isTrue);

    await tester.tap(find.text('Nhắc lại sau 10 phút'));
    await tester.pump();
    expect(alarmSnooze.isRinging, isFalse);
    expect(nativeSnooze.alarmStops, 1);
  });

  testWidgets(
      'AC2: DoseReminderScreen stops alarm on skip',
      (tester) async {
    final nativeSkip = FakeReminderSoundNative();
    final alarmSkip = ReminderAlarmController(
      native: nativeSkip,
      soundProvider: () => ReminderSounds.gentle,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final argsSkip = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      alarm: alarmSkip,
    );

    await tester.pumpWidget(MaterialApp(
      home: DoseReminderScreen(arguments: argsSkip),
    ));
    await tester.pump();
    expect(alarmSkip.isRinging, isTrue);

    await tester.tap(find.text('Bỏ qua liều này'));
    await tester.pump();
    expect(alarmSkip.isRinging, isFalse);
    expect(nativeSkip.alarmStops, 1);
  });

  testWidgets(
      'AC3/Q1-A: DoseReminderScreen auto-stops alarm after 5 minutes without recording dose or cancelling repeat',
      (tester) async {
    final native = FakeReminderSoundNative();
    final outbox = _FakeDoseOutbox();
    final scheduler = _FakeReminderScheduler();
    final alarm = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.chime,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final args = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: outbox,
      scheduler: scheduler,
      clock: fixedClock,
      alarm: alarm,
    );

    await tester.pumpWidget(MaterialApp(
      home: DoseReminderScreen(arguments: args),
    ));
    await tester.pump();
    expect(alarm.isRinging, isTrue);

    await tester.pump(const Duration(minutes: 5));

    expect(alarm.isRinging, isFalse);
    expect(native.alarmStops, 1);
    expect(outbox.enqueued, isEmpty);
    expect(scheduler.cancelCalls, 0);
    // Q1-A: màn nhắc vẫn giữ nguyên trên màn hình.
    expect(find.byType(DoseReminderScreen), findsOneWidget);
  });

  testWidgets(
      'AC8: DoseReminderScreen with caregiver sender does not start alarm',
      (tester) async {
    final native = FakeReminderSoundNative();
    final alarm = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.urgent,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final args = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      sender: 'Con gái',
      alarm: alarm,
    );

    await tester.pumpWidget(MaterialApp(
      home: DoseReminderScreen(arguments: args),
    ));
    await tester.pump();

    expect(alarm.isRinging, isFalse);
    expect(native.alarmStarts, isEmpty);
  });

  testWidgets(
      'AC1/AC2: SimpleModeReminderScreen starts alarm and stops on close',
      (tester) async {
    final native = FakeReminderSoundNative();
    final alarm = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.friendly,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    final args = DoseReminderRouteArguments(
      group: _sampleGroup(),
      outbox: _FakeDoseOutbox(),
      scheduler: _FakeReminderScheduler(),
      clock: fixedClock,
      alarm: alarm,
    );

    await tester.pumpWidget(MaterialApp(
      home: SimpleModeReminderScreen(
        arguments: args,
        feedback: _SilentSimpleModeFeedback(),
      ),
    ));
    await tester.pump();

    expect(native.alarmStarts, hasLength(1));
    expect(alarm.isRinging, isTrue);

    await tester.tap(find.byKey(const Key('simple-mode-reminder-close')));
    await tester.pump();

    expect(alarm.isRinging, isFalse);
    expect(native.alarmStops, 1);
  });
}
