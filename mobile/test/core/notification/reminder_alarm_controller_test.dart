import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:drugtime_mobile/core/notification/reminder_alarm_controller.dart';
import 'package:drugtime_mobile/core/notification/reminder_sound.dart';

import '../../features/profile/profile_widget_helpers.dart';

void main() {
  test('AC1/AC4: starts looping alarm with selected builtin, system, or custom sound and vibrate',
      () async {
    final samples = <ReminderSound>[
      ReminderSounds.chime,
      ReminderSounds.urgent,
      ReminderSounds.system,
      const ReminderSound.custom(
        'custom_1',
        'DrugTime nhắc nhở 1',
        'content://media/external/audio/media/1',
      ),
    ];

    for (final sound in samples) {
      final native = FakeReminderSoundNative();
      final controller = ReminderAlarmController(
        native: native,
        soundProvider: () => sound,
        vibrateProvider: () => true,
        onLog: (_) {},
      );

      await controller.start();

      expect(controller.isRinging, isTrue, reason: sound.id);
      expect(native.alarmStarts, hasLength(1), reason: sound.id);
      expect(native.alarmStarts.single.sound.id, sound.id);
      expect(native.alarmStarts.single.vibrate, isTrue);
      expect(
        native.alarmStarts.single.maxDuration,
        const Duration(minutes: 5),
      );
      await controller.stop();
    }
  });

  testWidgets(
      'AC2: manual stop immediately stops native alarm and cancels 5-minute timer',
      (tester) async {
    final native = FakeReminderSoundNative();
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.chime,
      vibrateProvider: () => true,
      onLog: (_) {},
    );

    await controller.start();
    expect(controller.isRinging, isTrue);

    await tester.pump(const Duration(seconds: 30));
    await controller.stop();

    expect(controller.isRinging, isFalse);
    expect(native.alarmStops, 1);

    // Qua mốc 5 phút cũng không gọi stopAlarm thêm lần nữa.
    await tester.pump(const Duration(minutes: 6));
    expect(native.alarmStops, 1);
  });

  testWidgets(
      'AC3: automatically stops after exactly 5 minutes (300s) when ignored',
      (tester) async {
    final native = FakeReminderSoundNative();
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.gentle,
      vibrateProvider: () => true,
      onLog: (_) {},
    );

    await controller.start();
    expect(controller.isRinging, isTrue);
    expect(native.alarmStops, 0);

    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(controller.isRinging, isTrue);
    expect(native.alarmStops, 0);

    await tester.pump(const Duration(seconds: 1));
    expect(controller.isRinging, isFalse);
    expect(native.alarmStops, 1);
  });

  test('AC5: vibrate=false disables vibration while keeping selected looping sound',
      () async {
    final native = FakeReminderSoundNative();
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.friendly,
      vibrateProvider: () => false,
      onLog: (_) {},
    );

    await controller.start();

    expect(controller.isRinging, isTrue);
    expect(native.alarmStarts.single.sound, ReminderSounds.friendly);
    expect(native.alarmStarts.single.vibrate, isFalse);
    await controller.stop();
  });

  test('AC6: silent + vibrate=true starts vibrate-only alarm; silent + vibrate=false does nothing',
      () async {
    final nativeVibrate = FakeReminderSoundNative();
    final vibrateOnly = ReminderAlarmController(
      native: nativeVibrate,
      soundProvider: () => ReminderSounds.silent,
      vibrateProvider: () => true,
      onLog: (_) {},
    );
    await vibrateOnly.start();
    expect(vibrateOnly.isRinging, isTrue);
    expect(nativeVibrate.alarmStarts.single.sound, ReminderSounds.silent);
    expect(nativeVibrate.alarmStarts.single.vibrate, isTrue);
    await vibrateOnly.stop();

    final nativeMuted = FakeReminderSoundNative();
    final fullyMuted = ReminderAlarmController(
      native: nativeMuted,
      soundProvider: () => ReminderSounds.silent,
      vibrateProvider: () => false,
      onLog: (_) {},
    );
    await fullyMuted.start();
    expect(fullyMuted.isRinging, isFalse);
    expect(nativeMuted.alarmStarts, isEmpty);
  });

  test('AC7: falls back to default chime when custom sound fails to start',
      () async {
    final native = _FailFirstAlarmNative();
    final logs = <String>[];
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => const ReminderSound.custom(
        'custom_missing',
        'DrugTime nhắc nhở 1',
        'content://media/external/audio/media/999',
      ),
      vibrateProvider: () => true,
      onLog: logs.add,
    );

    await controller.start();

    expect(controller.isRinging, isTrue);
    expect(native.attemptedIds, ['custom_missing', ReminderSounds.fallback.id]);
    expect(logs, isNotEmpty);
    await controller.stop();
  });

  test('AC7: does not throw if both primary and fallback alarm start fail',
      () async {
    final native = _AlwaysFailAlarmNative();
    final logs = <String>[];
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => const ReminderSound.custom(
        'custom_broken',
        'DrugTime nhắc nhở 1',
        'content://media/external/audio/media/404',
      ),
      vibrateProvider: () => true,
      onLog: logs.add,
    );

    await controller.start();

    expect(controller.isRinging, isFalse);
    expect(logs.length, 2);
  });

  test('AC8: manual caregiver reminder never starts looping alarm', () async {
    final native = FakeReminderSoundNative();
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.urgent,
      vibrateProvider: () => true,
      onLog: (_) {},
    );

    await controller.start(isManualCaregiverReminder: true);

    expect(controller.isRinging, isFalse);
    expect(controller.hasStarted, isFalse);
    expect(native.alarmStarts, isEmpty);
  });

  test('Q2-A: one-shot guard prevents restarting alarm after unlock/stop',
      () async {
    final native = FakeReminderSoundNative();
    final controller = ReminderAlarmController(
      native: native,
      soundProvider: () => ReminderSounds.chime,
      vibrateProvider: () => true,
      onLog: (_) {},
    );

    await controller.start();
    await controller.stop();
    await controller.start();

    expect(native.alarmStarts, hasLength(1));
    expect(controller.isRinging, isFalse);
  });
}

class _FailFirstAlarmNative extends FakeReminderSoundNative {
  final attemptedIds = <String>[];

  @override
  Future<void> startAlarm({
    required ReminderSound sound,
    required bool vibrate,
    required Duration maxDuration,
  }) async {
    attemptedIds.add(sound.id);
    if (attemptedIds.length == 1) {
      throw PlatformException(code: 'alarm_failed', message: 'missing file');
    }
    await super.startAlarm(
      sound: sound,
      vibrate: vibrate,
      maxDuration: maxDuration,
    );
  }
}

class _AlwaysFailAlarmNative extends FakeReminderSoundNative {
  @override
  Future<void> startAlarm({
    required ReminderSound sound,
    required bool vibrate,
    required Duration maxDuration,
  }) async {
    throw PlatformException(code: 'alarm_failed', message: 'hardware error');
  }
}
