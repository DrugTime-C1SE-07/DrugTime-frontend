import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/notification_service.dart';
import 'package:drugtime_mobile/core/notification/notification_preferences.dart';
import 'package:drugtime_mobile/core/notification/reminder_notification_scheduler.dart';
import 'package:drugtime_mobile/core/notification/reminder_occurrence_generator.dart';
import 'package:drugtime_mobile/core/notification/reminder_sound.dart';

class ScheduledCallRecord {
  ScheduledCallRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
    required this.notificationDetails,
    required this.androidScheduleMode,
    required this.uiLocalNotificationDateInterpretation,
    this.payload,
    this.matchDateTimeComponents,
  });

  final int id;
  final String? title;
  final String? body;
  final tz.TZDateTime scheduledDate;
  final NotificationDetails notificationDetails;
  final AndroidScheduleMode androidScheduleMode;
  final UILocalNotificationDateInterpretation
      uiLocalNotificationDateInterpretation;
  final String? payload;
  final DateTimeComponents? matchDateTimeComponents;
}

class MockReminderNotificationPlatform implements NotificationPlatform {
  final List<ScheduledCallRecord> zonedScheduleCalls = [];
  final List<int> cancelCalls = [];
  List<PendingNotificationRequest> pendingRequests = [];
  bool shouldThrowOnExactAlarm = false;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async {
    return true;
  }

  @override
  Future<void> createNotificationChannel(
      AndroidNotificationChannel channel) async {}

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
  }) async {
    if (shouldThrowOnExactAlarm &&
        androidScheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
      throw Exception('exact_alarms_not_permitted');
    }

    zonedScheduleCalls.add(
      ScheduledCallRecord(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: androidScheduleMode,
        uiLocalNotificationDateInterpretation:
            uiLocalNotificationDateInterpretation,
        payload: payload,
        matchDateTimeComponents: matchDateTimeComponents,
      ),
    );
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelCalls.add(id);
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    return pendingRequests;
  }

  @override
  Future<NotificationAppLaunchDetails?>
      getNotificationAppLaunchDetails() async => null;

  @override
  Future<bool?> requestFullScreenIntentPermission() async => true;

  @override
  Future<void> deleteNotificationChannel(String channelId) async {}
}

void main() {
  late tz.Location vnLocation;
  late MockReminderNotificationPlatform mockPlatform;

  setUpAll(() {
    tz_data.initializeTimeZones();
    vnLocation = tz.getLocation('Asia/Ho_Chi_Minh');
  });

  setUp(() {
    mockPlatform = MockReminderNotificationPlatform();
  });

  group(
      'ReminderNotificationScheduler.scheduleOccurrences (AC1, AC2, AC3, AC7)',
      () {
    test(
        'AC1: schedules N future occurrences via zonedSchedule with exactAllowWhileIdle, correct ID, payload, Vietnam timezone, channel and action button',
        () async {
      // Giả lập đồng hồ hiện tại là 07:00 UTC ngày 2026-10-08
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
      );

      // 08:00 VN ngày 2026-10-09 là 01:00 UTC (tương lai)
      final occ1 = ReminderOccurrence(
        medicationScheduleId: 10,
        scheduledAt: DateTime.utc(2026, 10, 9, 1, 0, 0),
      );
      // 12:00 VN ngày 2026-10-09 là 05:00 UTC (tương lai)
      final occ2 = ReminderOccurrence(
        medicationScheduleId: 11,
        scheduledAt: DateTime.utc(2026, 10, 9, 5, 0, 0),
      );

      await scheduler.scheduleOccurrences([occ1, occ2]);

      expect(mockPlatform.zonedScheduleCalls.length, 2);

      // Kiểm tra cuộc gọi 1
      final call1 = mockPlatform.zonedScheduleCalls[0];
      final expectedId1 = notificationIdFor(10, occ1.scheduledAt);
      expect(call1.id, expectedId1);
      expect(call1.title, 'Nhắc uống thuốc');
      // NT-02: Không chứa tên thuốc trên màn khóa
      expect(call1.body, contains('Đã đến giờ uống thuốc'));
      expect(call1.body, isNot(contains('Paracetamol')));

      // Thời gian chuyển sang Asia/Ho_Chi_Minh (+7)
      expect(call1.scheduledDate.location.name, 'Asia/Ho_Chi_Minh');
      expect(call1.scheduledDate.year, 2026);
      expect(call1.scheduledDate.month, 10);
      expect(call1.scheduledDate.day, 9);
      expect(call1.scheduledDate.hour, 8); // 01:00 UTC + 7 = 08:00 VN
      expect(call1.scheduledDate.minute, 0);

      // Payload JSON hợp lệ
      final parsedPayload1 = NotificationPayload.tryParse(call1.payload);
      expect(parsedPayload1, isNotNull);
      expect(parsedPayload1!.medicationScheduleId, 10);
      expect(parsedPayload1.scheduledAt, occ1.scheduledAt);

      // Channel details và Nút action "Đã uống"
      final androidDetails = call1.notificationDetails.android;
      expect(androidDetails, isNotNull);
      expect(androidDetails!.channelId, NotificationService.reminderChannelId);
      expect(
          call1.androidScheduleMode, AndroidScheduleMode.exactAllowWhileIdle);
      expect(call1.uiLocalNotificationDateInterpretation,
          UILocalNotificationDateInterpretation.absoluteTime);

      // Full-Screen Intent, Alarm category và Brand color theme (Ảnh 4)
      expect(androidDetails.fullScreenIntent, isTrue);
      expect(androidDetails.category, AndroidNotificationCategory.alarm);
      expect(androidDetails.color, const Color(0xFF004D40));

      // Kiểm tra cuộc gọi 2
      final call2 = mockPlatform.zonedScheduleCalls[1];
      expect(call2.id, notificationIdFor(11, occ2.scheduledAt));
      expect(call2.scheduledDate.hour, 12);
    });

    test('AC6d: reminder has a single Đã uống action without UI, generic text',
        () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => DateTime.utc(2026, 10, 8, 7),
      );
      await scheduler.scheduleOccurrences([
        ReminderOccurrence(
          medicationScheduleId: 10,
          scheduledAt: DateTime.utc(2026, 10, 9, 1),
        ),
      ]);

      final call = mockPlatform.zonedScheduleCalls.single;
      final action = call.notificationDetails.android!.actions!.single;
      expect(action.id, ReminderNotificationScheduler.actionTakeDose);
      expect(action.title, 'Đã uống');
      expect(action.showsUserInterface, isFalse);
      expect(action.cancelNotification, isTrue);
      // QD-26: màn khóa chỉ thấy nội dung chung.
      expect(call.title, ReminderNotificationScheduler.defaultTitle);
      expect(call.body, ReminderNotificationScheduler.defaultBody);
    });

    test(
        'AC2: skips occurrences scheduled in the past or at current clock time (scheduledAt <= now)',
        () async {
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
      );

      final pastOcc = ReminderOccurrence(
        medicationScheduleId: 10,
        scheduledAt: DateTime.utc(2026, 10, 8, 6, 59, 59),
      );
      final exactNowOcc = ReminderOccurrence(
        medicationScheduleId: 11,
        scheduledAt: DateTime.utc(2026, 10, 8, 7, 0, 0),
      );
      final futureOcc = ReminderOccurrence(
        medicationScheduleId: 12,
        scheduledAt: DateTime.utc(2026, 10, 8, 7, 0, 1),
      );

      await scheduler.scheduleOccurrences([pastOcc, exactNowOcc, futureOcc]);

      // Chỉ có 1 lượt tương lai duy nhất được lên lịch
      expect(mockPlatform.zonedScheduleCalls.length, 1);
      expect(mockPlatform.zonedScheduleCalls.first.id,
          notificationIdFor(12, futureOcc.scheduledAt));
    });

    test(
        'iOS 64-cap (Task 2.07 / SCRUM-58): limits scheduled notifications to closest 64 on iOS',
        () async {
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
        targetPlatform: TargetPlatform.iOS,
      );

      final occurrences = List.generate(
        100,
        (i) => ReminderOccurrence(
          medicationScheduleId: 10 + i,
          scheduledAt: nowUtc.add(Duration(hours: i + 1)),
        ),
      );

      await scheduler.scheduleOccurrences(occurrences);

      expect(mockPlatform.zonedScheduleCalls.length, 64);
      expect(
        mockPlatform.zonedScheduleCalls.last.scheduledDate,
        tz.TZDateTime.from(nowUtc.add(const Duration(hours: 64)), vnLocation),
      );
    });

    test(
        'AC3: detects hash ID collisions, drops second colliding occurrence with log, keeps original scheduledAt',
        () async {
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final logMessages = <String>[];
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
        onLog: (msg) => logMessages.add(msg),
      );

      final scheduledAt = DateTime.utc(2026, 10, 9, 1, 0, 0);
      // 2 lượt có cùng scheduleId và cùng scheduledAt (hoặc va chạm băm)
      final occ1 = ReminderOccurrence(
        medicationScheduleId: 10,
        scheduledAt: scheduledAt,
      );
      final occ2 = ReminderOccurrence(
        medicationScheduleId: 10,
        scheduledAt: scheduledAt,
      );

      await scheduler.scheduleOccurrences([occ1, occ2]);

      // Bỏ qua lượt trùng thứ hai
      expect(mockPlatform.zonedScheduleCalls.length, 1);
      expect(logMessages.any((msg) => msg.contains('Va chạm ID thông báo')),
          isTrue);
      // Mốc thời gian giữ nguyên, không bị tịnh tiến
      expect(mockPlatform.zonedScheduleCalls.first.scheduledDate.hour, 8);
    });

    test(
        'AC7: falls back to inexactAllowWhileIdle and logs warning when exact alarm throws exception',
        () async {
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final logMessages = <String>[];
      mockPlatform.shouldThrowOnExactAlarm = true;

      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
        onLog: (msg) => logMessages.add(msg),
      );

      final futureOcc = ReminderOccurrence(
        medicationScheduleId: 10,
        scheduledAt: DateTime.utc(2026, 10, 9, 1, 0, 0),
      );

      await scheduler.scheduleOccurrences([futureOcc]);

      // Cuộc gọi thành công sau fallback sang inexactAllowWhileIdle
      expect(mockPlatform.zonedScheduleCalls.length, 1);
      final call = mockPlatform.zonedScheduleCalls.first;
      expect(
          call.androidScheduleMode, AndroidScheduleMode.inexactAllowWhileIdle);
      expect(
        logMessages.any((msg) =>
            msg.contains('exact_alarms_not_permitted') ||
            msg.contains('inexactAllowWhileIdle')),
        isTrue,
      );
    });
  });

  group('Khử trùng thông báo cùng giờ', () {
    final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
    final at = DateTime.utc(2026, 10, 9, 1, 0, 0);

    ReminderNotificationScheduler build() => ReminderNotificationScheduler(
          platform: mockPlatform,
          location: vnLocation,
          clockProvider: () => nowUtc,
        );

    test('nhiều thuốc cùng mốc giờ chỉ lên lịch một thông báo đại diện',
        () async {
      await build().scheduleOccurrences([
        ReminderOccurrence(medicationScheduleId: 30, scheduledAt: at),
        ReminderOccurrence(medicationScheduleId: 10, scheduledAt: at),
        ReminderOccurrence(medicationScheduleId: 20, scheduledAt: at),
      ]);

      expect(mockPlatform.zonedScheduleCalls, hasLength(1));
      // Thuốc ID nhỏ nhất làm đại diện.
      expect(
          mockPlatform.zonedScheduleCalls.single.id, notificationIdFor(10, at));
    });

    test('hủy thuốc đại diện lên lịch lại cho thuốc còn lại cùng giờ',
        () async {
      final scheduler = build();
      await scheduler.scheduleOccurrences([
        ReminderOccurrence(medicationScheduleId: 10, scheduledAt: at),
        ReminderOccurrence(medicationScheduleId: 20, scheduledAt: at),
      ]);
      mockPlatform.zonedScheduleCalls.clear();

      await scheduler.cancelOccurrence(scheduleId: 10, scheduledAt: at);

      expect(mockPlatform.cancelCalls,
          [notificationIdFor(10, at), repeatNotificationIdFor(10, at)]);
      expect(mockPlatform.zonedScheduleCalls, hasLength(1));
      expect(
          mockPlatform.zonedScheduleCalls.single.id, notificationIdFor(20, at));
    });

    test('hủy thuốc cuối cùng của mốc giờ không lên lịch lại', () async {
      final scheduler = build();
      await scheduler.scheduleOccurrences([
        ReminderOccurrence(medicationScheduleId: 10, scheduledAt: at),
      ]);
      mockPlatform.zonedScheduleCalls.clear();

      await scheduler.cancelOccurrence(scheduleId: 10, scheduledAt: at);

      expect(mockPlatform.zonedScheduleCalls, isEmpty);
    });
  });

  group('ReminderNotificationScheduler.cancelOccurrence (AC4)', () {
    test('AC4: cancels exact notification ID idempotently', () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
      );

      final targetTime = DateTime.utc(2026, 10, 9, 1, 0, 0);
      await scheduler.cancelOccurrence(
        medicationScheduleId: 42,
        scheduledAt: targetTime,
      );

      // Kèm lượt "nhắc lại nếu bỏ lỡ" của cùng liều.
      final expected = [
        notificationIdFor(42, targetTime),
        repeatNotificationIdFor(42, targetTime),
      ];
      expect(mockPlatform.cancelCalls, expected);

      // Gọi lần 2 vẫn không sinh lỗi (idempotent)
      await scheduler.cancelOccurrence(
        medicationScheduleId: 42,
        scheduledAt: targetTime,
      );
      expect(mockPlatform.cancelCalls, [...expected, ...expected]);
    });
  });

  group('ReminderNotificationScheduler.cancelAllForSchedule (AC5)', () {
    test(
        'AC5: cancels only matching pending requests, ignores corrupt payloads',
        () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
      );

      final payloadMatching1 = NotificationPayload(
        medicationScheduleId: 88,
        scheduledAt: DateTime.utc(2026, 10, 9, 1, 0, 0),
      );
      final payloadMatching2 = NotificationPayload(
        medicationScheduleId: 88,
        scheduledAt: DateTime.utc(2026, 10, 9, 5, 0, 0),
      );
      final payloadOther = NotificationPayload(
        medicationScheduleId: 99,
        scheduledAt: DateTime.utc(2026, 10, 9, 1, 0, 0),
      );

      mockPlatform.pendingRequests = [
        PendingNotificationRequest(
          101,
          'Nhắc',
          'Đến giờ',
          payloadMatching1.serialize(),
        ),
        PendingNotificationRequest(
          102,
          'Nhắc',
          'Đến giờ',
          payloadOther.serialize(),
        ),
        PendingNotificationRequest(
          103,
          'Nhắc',
          'Đến giờ',
          payloadMatching2.serialize(),
        ),
        const PendingNotificationRequest(
          104,
          'Nhắc',
          'Đến giờ',
          'corrupt-json-string',
        ),
        const PendingNotificationRequest(
          105,
          'Nhắc',
          'Đến giờ',
          null,
        ),
      ];

      await scheduler.cancelAllForSchedule(88);

      // Chỉ hủy request 101 và 103 (khớp scheduleId 88)
      expect(mockPlatform.cancelCalls, [101, 103]);
    });
  });

  group('ReminderNotificationScheduler.handleNotificationResponse (AC6)', () {
    test('AC6: invokes onTakeDose callback and cancels notification', () async {
      NotificationPayload? receivedPayload;
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        onTakeDose: (payload) async {
          receivedPayload = payload;
        },
      );

      final scheduledAt = DateTime.utc(2026, 10, 9, 1, 0, 0);
      final payload = NotificationPayload(
        medicationScheduleId: 77,
        scheduledAt: scheduledAt,
      );

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: 'take_dose',
        id: 555,
        payload: payload.serialize(),
      );

      await scheduler.handleNotificationResponse(response);

      expect(receivedPayload, isNotNull);
      expect(receivedPayload!.medicationScheduleId, 77);
      expect(receivedPayload!.scheduledAt, scheduledAt);
      expect(mockPlatform.cancelCalls, contains(555));
    });

    test('AC6: safely ignores corrupt payload or other action without error',
        () async {
      NotificationPayload? receivedPayload;
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        onTakeDose: (payload) async {
          receivedPayload = payload;
        },
      );

      // Action khác 'take_dose'
      await scheduler.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: 'snooze',
          id: 556,
          payload: 'some-payload',
        ),
      );
      expect(receivedPayload, isNull);

      // Payload hỏng
      await scheduler.handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: 'take_dose',
          id: 557,
          payload: 'corrupt-json',
        ),
      );
      expect(receivedPayload, isNull);
    });
  });

  group('ReminderNotificationScheduler.snooze (AC5, AC8)', () {
    test(
        'schedules snooze notification at remindAt with fullScreenIntent, category alarm, correct id and payload',
        () async {
      final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
      );

      final scheduledAt = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final remindAt = DateTime.utc(2026, 10, 8, 7, 10, 0);

      await scheduler.snooze(
        medicationScheduleId: 42,
        scheduledAt: scheduledAt,
        remindAt: remindAt,
      );

      expect(mockPlatform.zonedScheduleCalls.length, 1);
      final call = mockPlatform.zonedScheduleCalls.first;
      expect(call.id, notificationIdFor(42, scheduledAt));
      expect(call.scheduledDate.hour, 14); // 07:10 UTC + 7 = 14:10 VN
      expect(call.scheduledDate.minute, 10);
      expect(call.notificationDetails.android!.fullScreenIntent, isTrue);
      expect(call.notificationDetails.android!.category,
          AndroidNotificationCategory.alarm);

      final payload = NotificationPayload.tryParse(call.payload);
      expect(payload, isNotNull);
      expect(payload!.medicationScheduleId, 42);
      expect(payload.scheduledAt, scheduledAt);
    });

    test('falls back to inexactAllowWhileIdle on snooze if exact alarm throws',
        () async {
      mockPlatform.shouldThrowOnExactAlarm = true;
      final logs = <String>[];
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        onLog: logs.add,
      );

      final scheduledAt = DateTime.utc(2026, 10, 8, 7, 0, 0);
      final remindAt = DateTime.utc(2026, 10, 8, 7, 10, 0);

      await scheduler.snooze(
        medicationScheduleId: 42,
        scheduledAt: scheduledAt,
        remindAt: remindAt,
      );

      expect(mockPlatform.zonedScheduleCalls.length, 1);
      expect(mockPlatform.zonedScheduleCalls.first.androidScheduleMode,
          AndroidScheduleMode.inexactAllowWhileIdle);
      expect(logs.any((l) => l.contains('Fallback')), isTrue);
    });
  });

  group('Selected reminder sound (S08-4a AC1, AC9, AC10)', () {
    final nowUtc = DateTime.utc(2026, 10, 8, 7, 0, 0);
    final occurrence = ReminderOccurrence(
      medicationScheduleId: 10,
      scheduledAt: DateTime.utc(2026, 10, 9, 1, 0, 0),
    );

    Future<List<AndroidNotificationDetails>> scheduleBoth(
        ReminderSound Function() sound) async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
        soundChannel: sound,
      );
      await scheduler.scheduleOccurrences([occurrence]);
      await scheduler.snooze(
        medicationScheduleId: 42,
        scheduledAt: nowUtc,
        remindAt: nowUtc.add(const Duration(minutes: 10)),
      );
      return [
        for (final call in mockPlatform.zonedScheduleCalls)
          call.notificationDetails.android!,
      ];
    }

    test('occurrences and snooze use the selected channel__AC1 AC9', () async {
      final details = await scheduleBoth(() => ReminderSounds.gentle);
      expect(details.map((d) => d.channelId),
          everyElement('drugtime_reminder_gentle_v2'));
      expect(details.first.sound, isA<RawResourceAndroidNotificationSound>());
      expect(details.first.sound!.sound, 'reminder_gentle');
      expect(details.first.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(
          details.first.vibrationPattern, ReminderSound.defaultVibrationPattern);
      expect(details.first.timeoutAfter, const Duration(minutes: 5).inMilliseconds);
      expect(details.first.additionalFlags,
          contains(ReminderNotificationScheduler.flagInsistent));
    });

    test('changing the selection applies to the next schedule__AC1', () async {
      var current = ReminderSounds.chime;
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
        soundChannel: () => current,
      );
      await scheduler.scheduleOccurrences([occurrence]);
      current = ReminderSounds.urgent;
      await scheduler.scheduleOccurrences([occurrence]);
      expect(
          mockPlatform.zonedScheduleCalls
              .map((c) => c.notificationDetails.android!.channelId),
          ['drugtime_reminder_chime_v2', 'drugtime_reminder_urgent_v2']);
    });

    test('silent keeps vibration and plays no sound__AC8', () async {
      final details = await scheduleBoth(() => ReminderSounds.silent);
      for (final d in details) {
        expect(d.playSound, isFalse);
        expect(d.enableVibration, isTrue);
        expect(d.vibrationPattern, ReminderSound.defaultVibrationPattern);
        expect(d.additionalFlags,
            contains(ReminderNotificationScheduler.flagInsistent));
      }
    });

    test('every sound keeps the alarm presentation unchanged__AC10', () async {
      for (final sound in [
        ...ReminderSounds.all,
        const ReminderSound.custom('custom_ab', 'DrugTime nhắc nhở 1',
            'content://media/external/audio/media/9'),
      ]) {
        mockPlatform = MockReminderNotificationPlatform();
        for (final d in await scheduleBoth(() => sound)) {
          expect(d.importance, Importance.max, reason: sound.id);
          expect(d.priority, Priority.high, reason: sound.id);
          expect(d.fullScreenIntent, isTrue, reason: sound.id);
          expect(d.category, AndroidNotificationCategory.alarm,
              reason: sound.id);
          expect(d.color, const Color(0xFF004D40), reason: sound.id);
          expect(d.channelDescription,
              NotificationService.reminderChannelDescription);
        }
        final first = mockPlatform.zonedScheduleCalls.first;
        expect(first.title, ReminderNotificationScheduler.defaultTitle);
        expect(first.body, ReminderNotificationScheduler.defaultBody);
      }
    });

    test('without a sound source the existing reminder channel is used__AC10',
        () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => nowUtc,
      );
      await scheduler.scheduleOccurrences([occurrence]);
      expect(
          mockPlatform
              .zonedScheduleCalls.single.notificationDetails.android!.channelId,
          NotificationService.reminderChannelId);
    });
  });

  group('Static source code checks (AC8)', () {
    test('AC8: scheduler source does not reference forbidden APIs', () {
      final forbiddenTerms = [
        'tz.local',
        'flutter_timezone',
        'DateTime.now()',
        'toLocal()',
        'timeZoneOffset',
      ];

      final file =
          File('lib/core/notification/reminder_notification_scheduler.dart');
      expect(file.existsSync(), isTrue, reason: '${file.path} must exist');
      final content = file.readAsStringSync();
      for (final term in forbiddenTerms) {
        expect(
          content.contains(term),
          isFalse,
          reason: '${file.path} must not contain "$term"',
        );
      }
    });
  });

  group('Tùy chọn ở màn Thông báo & Nhắc nhở', () {
    final now = DateTime.utc(2026, 10, 8, 7);
    final occ = ReminderOccurrence(
      medicationScheduleId: 10,
      scheduledAt: DateTime.utc(2026, 10, 9, 1),
    );
    ReminderNotificationScheduler build(ReminderPreferences prefs) =>
        ReminderNotificationScheduler(
          platform: mockPlatform,
          location: vnLocation,
          clockProvider: () => now,
          preferences: () => prefs,
        );
    AndroidNotificationDetails android(ScheduledCallRecord call) =>
        call.notificationDetails.android!;

    test('tắt nhắc nhở: không lập thông báo nào', () async {
      await build(const ReminderPreferences(enabled: false))
          .scheduleOccurrences([occ]);
      expect(mockPlatform.zonedScheduleCalls, isEmpty);
    });

    test('mặc định: rung, kèm nhắc lại sau 10 phút', () async {
      await build(const ReminderPreferences()).scheduleOccurrences([occ]);
      final calls = mockPlatform.zonedScheduleCalls;
      expect(calls, hasLength(2));
      for (final call in calls) {
        expect(android(call).enableVibration, isTrue);
        expect(android(call).channelId, ReminderSounds.system.channelId);
      }
      expect(calls[1].scheduledDate.toUtc(),
          occ.scheduledAt.add(const Duration(minutes: 10)));
    });

    test('tắt rung: channel riêng không rung', () async {
      await build(const ReminderPreferences(vibrate: false))
          .scheduleOccurrences([occ]);
      expect(mockPlatform.zonedScheduleCalls, hasLength(2));
      for (final call in mockPlatform.zonedScheduleCalls) {
        final details = android(call);
        expect(details.enableVibration, isFalse);
        expect(details.vibrationPattern, isNull);
        expect(details.channelId,
            '${ReminderSounds.system.channelId}_no_vibration');
      }
    });

    test('AC6: im lặng và tắt rung không gắn FLAG_INSISTENT và không có vibrationPattern',
        () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => now,
        soundChannel: () => ReminderSounds.silent,
        preferences: () => const ReminderPreferences(vibrate: false),
      );
      await scheduler.scheduleOccurrences([occ]);
      final details = android(mockPlatform.zonedScheduleCalls.first);
      expect(details.playSound, isFalse);
      expect(details.enableVibration, isFalse);
      expect(details.vibrationPattern, isNull);
      expect(details.additionalFlags, isNull);
    });

    test(
        'TC-606-06: nhắc lại nếu bỏ lỡ: thêm lượt sau 10 phút, payload is_repeat=true, ID khác (QD-20)',
        () async {
      await build(const ReminderPreferences(repeatIfMissed: true))
          .scheduleOccurrences([occ]);
      final calls = mockPlatform.zonedScheduleCalls;
      expect(calls, hasLength(2));
      expect(calls[1].id, repeatNotificationIdFor(10, occ.scheduledAt));
      expect(calls[1].id, isNot(calls[0].id));
      expect((jsonDecode(calls[1].payload!) as Map)['is_repeat'], isTrue);
      expect(calls[1].scheduledDate.toUtc(),
          occ.scheduledAt.add(const Duration(minutes: 10)));
    });

    test(
        'iOS: nhắc lại chiếm chỗ nên chỉ lập 64 thông báo gần nhất theo giờ phát',
        () async {
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => now,
        targetPlatform: TargetPlatform.iOS,
        preferences: () => const ReminderPreferences(repeatIfMissed: true),
      );
      await scheduler.scheduleOccurrences([
        for (var i = 0; i < 40; i++)
          ReminderOccurrence(
              medicationScheduleId: 10,
              scheduledAt: DateTime.utc(2026, 10, 9).add(Duration(hours: i))),
      ]);
      expect(mockPlatform.zonedScheduleCalls, hasLength(64));
    });

    test(
        'TC-606-07: handleNotificationResponse take_dose hủy cả lượt gốc và lượt nhắc lại +10 phút',
        () async {
      final scheduledAt = DateTime.utc(2026, 10, 9, 1);
      final scheduler = build(const ReminderPreferences(repeatIfMissed: true));
      await scheduler.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: 'take_dose',
          id: 555,
          payload: NotificationPayload(
            medicationScheduleId: 10,
            scheduledAt: scheduledAt,
          ).serialize(),
        ),
      );
      expect(
        mockPlatform.cancelCalls,
        containsAll([
          555,
          notificationIdFor(10, scheduledAt),
          repeatNotificationIdFor(10, scheduledAt),
        ]),
      );
    });

    test(
        'TC-606-08: xác nhận 1 thuốc trong nhóm ở [scheduledAt, scheduledAt+10m) lập lại nhắc +10m cho thuốc còn lại',
        () async {
      final at = DateTime.utc(2026, 10, 9, 1, 0); // 08:00 VN
      final inWindowNow = DateTime.utc(2026, 10, 9, 1, 5); // 08:05 VN
      final scheduler = ReminderNotificationScheduler(
        platform: mockPlatform,
        location: vnLocation,
        clockProvider: () => inWindowNow,
        preferences: () => const ReminderPreferences(repeatIfMissed: true),
      );
      await scheduler.scheduleOccurrences([
        ReminderOccurrence(medicationScheduleId: 10, scheduledAt: at),
        ReminderOccurrence(medicationScheduleId: 20, scheduledAt: at),
      ]);
      expect(mockPlatform.zonedScheduleCalls.single.id,
          repeatNotificationIdFor(10, at));
      mockPlatform.zonedScheduleCalls.clear();

      await scheduler.cancelOccurrence(scheduleId: 10, scheduledAt: at);
      expect(
        mockPlatform.cancelCalls,
        containsAll([
          notificationIdFor(10, at),
          repeatNotificationIdFor(10, at),
        ]),
      );
      expect(mockPlatform.zonedScheduleCalls, hasLength(1));
      expect(mockPlatform.zonedScheduleCalls.single.id,
          repeatNotificationIdFor(20, at));
      expect(mockPlatform.zonedScheduleCalls.single.scheduledDate.toUtc(),
          at.add(const Duration(minutes: 10)));
    });

    test('hủy lượt và hoãn cữ đều bỏ lượt nhắc lại', () async {
      final scheduler = build(const ReminderPreferences(repeatIfMissed: true));
      final repeatId = repeatNotificationIdFor(10, occ.scheduledAt);
      await scheduler.cancelOccurrence(
          scheduleId: 10, scheduledAt: occ.scheduledAt);
      expect(mockPlatform.cancelCalls,
          [notificationIdFor(10, occ.scheduledAt), repeatId]);
      mockPlatform.cancelCalls.clear();
      await scheduler.snooze(
          medicationScheduleId: 10,
          scheduledAt: occ.scheduledAt,
          remindAt: occ.scheduledAt.add(const Duration(minutes: 10)));
      expect(mockPlatform.cancelCalls, [repeatId]);
      expect(mockPlatform.zonedScheduleCalls.single.id,
          notificationIdFor(10, occ.scheduledAt));
    });
  });
}
