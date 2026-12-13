import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/notification_service.dart';

class FamilyPlatform extends MockNotificationPlatform
    implements FamilyNotificationPlatform {
  final ids = <int>[];
  int familyClears = 0;
  @override
  Future<void> showFamily(int id, String body) async {
    ids.add(id);
  }

  @override
  Future<void> clearFamily() async {
    familyClears++;
  }
}

class CatalogRemovedPlatform extends FamilyPlatform
    implements CatalogRemovalNotificationPlatform {
  final shown = <(int, String)>[];
  @override
  Future<void> showCatalogRemoved(int id, String body) async {
    shown.add((id, body));
  }
}

class MissedFamilyPlatform extends FamilyPlatform
    implements MissedFamilyNotificationPlatform {
  final shown = <(int, String)>[];
  @override
  Future<void> showMissedFamily(int id, String body) async {
    shown.add((id, body));
  }
}

class ReceivedReminderPlatform extends FamilyPlatform
    implements DoseReminderNotificationPlatform {
  final received = <int>[];
  int receivedClears = 0;
  @override
  Future<void> showReceivedReminder(int id, String body) async {
    received.add(id);
  }

  @override
  Future<void> clearReceivedReminders() async {
    receivedClears++;
  }
}

class MockNotificationPlatform implements NotificationPlatform {
  int initializeCallCount = 0;
  InitializationSettings? lastSettings;
  DidReceiveNotificationResponseCallback? onResponseCallback;
  final List<AndroidNotificationChannel> createdChannels = [];
  final List<String> deletedChannels = [];

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async {
    initializeCallCount++;
    lastSettings = settings;
    onResponseCallback = onDidReceiveNotificationResponse;
    return true;
  }

  @override
  Future<void> createNotificationChannel(
      AndroidNotificationChannel channel) async {
    createdChannels.add(channel);
  }

  @override
  Future<void> deleteNotificationChannel(String channelId) async {
    deletedChannels.add(channelId);
  }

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
      getNotificationAppLaunchDetails() async => null;

  @override
  Future<bool?> requestFullScreenIntentPermission() async => true;
}

void main() {
  test(
      'received reminder taps, cold start IDs and clears use a separate namespace',
      () async {
    final platform = ReceivedReminderPlatform();
    final service = NotificationService(platform: platform);
    await service.init();
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'dose_reminder:7'));
    expect(service.consumeReceivedReminderId(), 7);
    expect(service.consumeFamilyId(), isNull);
    expect(service.pendingPayload, isNull);
    final taps = <int?>[];
    service.onReceivedReminderAction = taps.add;
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'dose_reminder:8'));
    expect(taps, [8]);
    await service.showReceivedReminder(8, 'generic');
    await service.clearFamily();
    expect(platform.received, [8]);
    expect(platform.receivedClears, 1);
  });
  test(
      'family namespace handles taps and clears family without replacing reminder handler',
      () async {
    final platform = FamilyPlatform();
    final service = NotificationService(platform: platform);
    await service.init();
    final taps = <int?>[];
    service.onFamilyAction = taps.add;
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'family:9'));
    expect(taps, [9]);
    expect(service.pendingPayload, isNull);
    await service.showFamily(9, 'Cảnh báo');
    await service.clearFamily();
    expect(platform.ids, [9]);
    expect(platform.familyClears, 1);
    service.onFamilyAction = null;
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'family:broken'));
    expect(service.consumeFamilyId(), isNull);
    expect(service.consumeInvalidFamilyPayload(), true);
  });
  test('catalog_removed: hiện thông báo chung, bấm vào không điều hướng',
      () async {
    final platform = CatalogRemovedPlatform();
    final service = NotificationService(platform: platform);
    await service.init();
    final family = <int?>[];
    NotificationPayload? reminder;
    service.onFamilyAction = family.add;
    service.setNotificationActionHandler((p) => reminder = p);

    await service.showCatalogRemoved(41, 'Cập nhật danh mục');
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'catalog_removed:41'));

    expect(platform.shown, [(41, 'Cập nhật danh mục')]);
    expect(platform.ids, isEmpty);
    expect(family, isEmpty);
    expect(reminder, isNull);
    expect(service.consumeFamilyId(), isNull);
    expect(service.consumeInvalidFamilyPayload(), isFalse);
    expect(service.pendingPayload, isNull);
  });
  test('missed_dose: chuyển tới nền tảng và bấm vào mở hộp thư như family',
      () async {
    final platform = MissedFamilyPlatform();
    final service = NotificationService(platform: platform);
    await service.init();

    await service.showMissedFamily(51, 'Bạn có cảnh báo mới về người thân');
    platform.onResponseCallback!(const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: 'family:51'));

    expect(platform.shown, [(51, 'Bạn có cảnh báo mới về người thân')]);
    expect(service.consumeFamilyId(), 51);
  });

  test('missed family details: full-screen, max importance, private, tag', () {
    final android = missedFamilyNotificationDetails(51).android!;

    expect(android.channelId, missedFamilyChannelId);
    expect(android.importance, Importance.max);
    expect(android.priority, Priority.high);
    expect(android.fullScreenIntent, isTrue);
    expect(android.category, AndroidNotificationCategory.alarm);
    expect(android.visibility, NotificationVisibility.private);
    expect(android.tag, 'family_alert_51');
  });

  test('init creates the high-importance missed family channel', () async {
    final platform = MockNotificationPlatform();
    final service = NotificationService(platform: platform);
    await service.init();

    final channel = platform.createdChannels
        .singleWhere((c) => c.id == missedFamilyChannelId);
    expect(channel.importance, Importance.max);
  });

  group('NotificationService.requestNotificationsPermission (M1)', () {
    test('forwards to a platform that can request the permission', () async {
      final platform = _PermissionPlatform();
      final service = NotificationService(platform: platform);

      expect(await service.requestNotificationsPermission(), isFalse);
      expect(platform.calls, 1);
    });

    test('returns true when the platform has no permission API', () async {
      final service = NotificationService(platform: MockNotificationPlatform());

      expect(await service.requestNotificationsPermission(), isTrue);
    });
  });

  group('NotificationService.init (AC7 & AC8)', () {
    late MockNotificationPlatform mockPlatform;

    setUp(() {
      mockPlatform = MockNotificationPlatform();
    });

    test(
        'AC7: initializes Asia/Ho_Chi_Minh and configures Android & Darwin channels',
        () async {
      final service = NotificationService(platform: mockPlatform);

      expect(service.isInitialized, isFalse);
      await service.init();
      expect(service.isInitialized, isTrue);

      // Verify timezone is loaded and points to Asia/Ho_Chi_Minh
      expect(service.location.name, 'Asia/Ho_Chi_Minh');
      final tzTime = tz.TZDateTime.from(
        DateTime.utc(2026, 10, 7, 1, 0, 0),
        service.location,
      );
      expect(tzTime.hour, 8); // UTC+7

      // Verify platform initialize settings
      expect(mockPlatform.initializeCallCount, 1);
      final settings = mockPlatform.lastSettings!;
      expect(settings.android?.defaultIcon, '@mipmap/ic_launcher');
      expect(settings.iOS?.requestAlertPermission, isFalse);
      expect(settings.iOS?.requestBadgePermission, isFalse);
      expect(settings.iOS?.requestSoundPermission, isFalse);

      // Verify Android notification channel
      expect(mockPlatform.createdChannels.length, 2);
      final channel = mockPlatform.createdChannels.first;
      expect(channel.id, 'drugtime_reminder_channel_v2');
      expect(channel.name, 'Nhắc uống thuốc');
      expect(channel.importance, Importance.max);
      expect(channel.enableVibration, isTrue);
      expect(channel.vibrationPattern, isNotNull);
      expect(channel.audioAttributesUsage, AudioAttributesUsage.alarm);
    });

    test('AC8: is idempotent when called repeatedly', () async {
      final service = NotificationService(platform: mockPlatform);

      await service.init();
      expect(mockPlatform.initializeCallCount, 1);
      expect(mockPlatform.createdChannels.length, 2);

      // Call init again: must not duplicate calls or throw errors
      await service.init();
      expect(mockPlatform.initializeCallCount, 1);
      expect(mockPlatform.createdChannels.length, 2);
      expect(service.isInitialized, isTrue);
    });
  });

  group('NotificationService actions (AC9)', () {
    late MockNotificationPlatform mockPlatform;

    setUp(() {
      mockPlatform = MockNotificationPlatform();
    });

    test('AC9: forwards parsed NotificationPayload when action is received',
        () async {
      NotificationPayload? receivedPayload;
      final service = NotificationService(
        platform: mockPlatform,
        onNotificationAction: (payload) {
          receivedPayload = payload;
        },
      );

      await service.init();
      expect(mockPlatform.onResponseCallback, isNotNull);

      final scheduledAt = DateTime.utc(2026, 10, 7, 1, 0, 0);
      final payload = NotificationPayload(
        medicationScheduleId: 99,
        scheduledAt: scheduledAt,
      );

      // Simulate plugin response callback
      mockPlatform.onResponseCallback!(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: payload.serialize(),
        ),
      );

      expect(receivedPayload, isNotNull);
      expect(receivedPayload!.medicationScheduleId, 99);
      expect(receivedPayload!.scheduledAt, scheduledAt);
    });

    test('AC9: ignores corrupt or invalid payload safely without throwing',
        () async {
      NotificationPayload? receivedPayload;
      final service = NotificationService(
        platform: mockPlatform,
        onNotificationAction: (payload) {
          receivedPayload = payload;
        },
      );

      await service.init();

      // Simulate plugin callback with corrupt json payload
      mockPlatform.onResponseCallback!(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: 'corrupt-string',
        ),
      );

      expect(receivedPayload, isNull);

      // Simulate plugin callback with null payload
      mockPlatform.onResponseCallback!(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: null,
        ),
      );

      expect(receivedPayload, isNull);
    });
  });

  test('deleteNotificationChannel reaches the Android plugin__AC6', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // The plugin singleton picks its Android implementation on first use.
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await DefaultNotificationPlatform()
        .deleteNotificationChannel('drugtime_reminder_custom_1');

    expect(calls.single.method, 'deleteNotificationChannel');
    expect(calls.single.arguments, 'drugtime_reminder_custom_1');
  });

  group('Static source code checks (AC10)', () {
    test('AC10: notification files do not reference forbidden APIs', () {
      final forbiddenTerms = [
        'tz.local',
        'flutter_timezone',
        'DateTime.now()',
        'toLocal()',
        'timeZoneOffset',
      ];

      final filesToCheck = [
        File('lib/core/notification/notification_id.dart'),
        File('lib/core/notification/notification_service.dart'),
      ];

      for (final file in filesToCheck) {
        expect(file.existsSync(), isTrue, reason: '${file.path} must exist');
        final content = file.readAsStringSync();
        for (final term in forbiddenTerms) {
          expect(
            content.contains(term),
            isFalse,
            reason: '${file.path} must not contain "$term"',
          );
        }
      }
    });
  });
}

class _PermissionPlatform extends MockNotificationPlatform
    implements NotificationPermissionPlatform {
  int calls = 0;

  @override
  Future<bool?> requestNotificationsPermission() async {
    calls++;
    return false;
  }
}
