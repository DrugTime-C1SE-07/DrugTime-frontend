import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/reminder_action_background.dart';
import 'package:drugtime_mobile/core/notification/reminder_sound.dart';
import '../../features/family/domain/entities/family_alert.dart';

const catalogRemovedTagPrefix = 'catalog_removed_';

/// Channel riêng cho cảnh báo liều bỏ lỡ: importance của channel đã tạo không đổi được,
/// nên không dùng lại `family_alerts` (defaultImportance).
const missedFamilyChannelId = 'family_alerts_high';
const missedFamilyChannelName = 'Cảnh báo liều bỏ lỡ của người thân';
const missedFamilyBody = 'Bạn có cảnh báo mới về người thân';

/// Cùng tag với bản notification của OS (`family_alert_<id>`) và id 0 nên thay thế bản đó.
NotificationDetails missedFamilyNotificationDetails(int id) =>
    NotificationDetails(
        android: AndroidNotificationDetails(
            missedFamilyChannelId, missedFamilyChannelName,
            importance: Importance.max,
            priority: Priority.high,
            fullScreenIntent: true,
            category: AndroidNotificationCategory.alarm,
            tag: 'family_alert_$id',
            visibility: NotificationVisibility.private));

/// Hiện từ isolate nền khi push data-only `missed_dose` đến lúc app đóng hoặc ở nền.
Future<void> showMissedFamilyInBackground(int id) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  await plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(const AndroidNotificationChannel(
          missedFamilyChannelId, missedFamilyChannelName,
          importance: Importance.max));
  await plugin.show(
      0, 'DrugTime', missedFamilyBody, missedFamilyNotificationDetails(id),
      payload: 'family:$id');
}

/// Thông báo full-screen cho liều bỏ lỡ của người thân; bấm vào mở hộp thư như `family:`.
abstract class MissedFamilyNotificationPlatform {
  Future<void> showMissedFamily(int id, String body);
}

abstract class FamilyNotificationPlatform {
  Future<void> showFamily(int id, String body);
  Future<void> clearFamily();
}

/// Thông báo chung "thuốc bị gỡ khỏi danh mục" (QD-36). Payload không điều hướng.
abstract class CatalogRemovalNotificationPlatform {
  Future<void> showCatalogRemoved(int id, String body);
}

abstract class DoseReminderNotificationPlatform {
  Future<void> showReceivedReminder(int id, String body);
  Future<void> clearReceivedReminders();
}

/// Nền tảng xin được quyền hiển thị thông báo (POST_NOTIFICATIONS, Android 13+).
abstract class NotificationPermissionPlatform {
  Future<bool?> requestNotificationsPermission();
}

/// Abstraction bọc plugin thông báo để dễ dàng test unit độc lập không cần thiết bị.
abstract class NotificationPlatform {
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  });

  Future<void> createNotificationChannel(AndroidNotificationChannel channel);

  Future<void> deleteNotificationChannel(String channelId) async {}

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
  });

  Future<void> cancel(int id, {String? tag});

  Future<List<PendingNotificationRequest>> pendingNotificationRequests();

  Future<NotificationAppLaunchDetails?>
      getNotificationAppLaunchDetails() async => null;

  Future<bool?> requestFullScreenIntentPermission() async => true;
}

/// Cài đặt mặc định của [NotificationPlatform] sử dụng [FlutterLocalNotificationsPlugin].
class DefaultNotificationPlatform
    implements
        NotificationPlatform,
        FamilyNotificationPlatform,
        CatalogRemovalNotificationPlatform,
        MissedFamilyNotificationPlatform,
        DoseReminderNotificationPlatform,
        NotificationPermissionPlatform {
  DefaultNotificationPlatform([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> showReceivedReminder(int id, String body) => _plugin.show(
      0,
      'DrugTime',
      'Bạn có lời nhắc mới trên DrugTime',
      NotificationDetails(
          android: AndroidNotificationDetails(
              'family_alerts', 'Cảnh báo người thân',
              tag: 'dose_reminder_$id',
              visibility: NotificationVisibility.private,
              fullScreenIntent: false)),
      payload: 'dose_reminder:$id');

  @override
  Future<void> clearReceivedReminders() async {
    for (final notification in await _plugin.getActiveNotifications()) {
      if (notification.tag?.startsWith('dose_reminder_') == true &&
          notification.id != null) {
        await _plugin.cancel(notification.id!, tag: notification.tag);
      }
    }
  }

  @override
  // Tag riêng cho từng cảnh báo; khớp remote để dọn được cả hai nguồn thông báo.
  Future<void> showFamily(int id, String body) => _plugin.show(
      0,
      'DrugTime',
      body,
      NotificationDetails(
          android: AndroidNotificationDetails(
              'family_alerts', 'Cảnh báo người thân',
              tag: 'family_alert_$id',
              visibility: NotificationVisibility.private,
              fullScreenIntent: false)),
      payload: 'family:$id');

  @override
  // Payload `catalog_removed:` không khớp luồng nào: bấm vào chỉ mở app.
  Future<void> showCatalogRemoved(int id, String body) => _plugin.show(
      0,
      'DrugTime',
      body,
      NotificationDetails(
          android: AndroidNotificationDetails(
              'family_alerts', 'Cảnh báo người thân',
              tag: '$catalogRemovedTagPrefix$id',
              visibility: NotificationVisibility.private,
              fullScreenIntent: false)),
      payload: 'catalog_removed:$id');

  @override
  Future<void> showMissedFamily(int id, String body) =>
      _plugin.show(0, 'DrugTime', body, missedFamilyNotificationDetails(id),
          payload: 'family:$id');

  @override
  Future<void> clearFamily() async {
    // Chỉ hủy tag người thân để giữ các thông báo nhắc uống thuốc đã lên lịch.
    final active = await _plugin.getActiveNotifications();
    for (final notification in active) {
      final tag = notification.tag;
      if ((tag?.startsWith('family_alert_') == true ||
              tag?.startsWith(catalogRemovedTagPrefix) == true) &&
          notification.id != null) {
        await _plugin.cancel(notification.id!, tag: notification.tag);
      }
    }
  }

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async {
    final result = await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: onReminderActionInBackground,
    );
    await createNotificationChannel(const AndroidNotificationChannel(
        'family_alerts', 'Cảnh báo người thân',
        importance: Importance.defaultImportance));
    return result;
  }

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel channel,
  ) async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  @override
  Future<void> deleteNotificationChannel(String channelId) async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.deleteNotificationChannel(channelId);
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
  }) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      notificationDetails,
      androidScheduleMode: androidScheduleMode,
      uiLocalNotificationDateInterpretation:
          uiLocalNotificationDateInterpretation,
      payload: payload,
      matchDateTimeComponents: matchDateTimeComponents,
    );
  }

  @override
  Future<void> cancel(int id, {String? tag}) {
    return _plugin.cancel(id, tag: tag);
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() {
    return _plugin.pendingNotificationRequests();
  }

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() {
    return _plugin.getNotificationAppLaunchDetails();
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    return _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  @override
  Future<bool?> requestFullScreenIntentPermission() async {
    return _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestFullScreenIntentPermission();
  }
}

/// Dịch vụ quản lý thông báo nhắc uống thuốc.
///
/// Khởi tạo múi giờ cố định Asia/Ho_Chi_Minh (UTC+7) và cấu hình kênh thông báo.
class NotificationService {
  NotificationService({
    NotificationPlatform? platform,
    this.onNotificationAction,
  })  : _platform = platform ?? DefaultNotificationPlatform(),
        _actionHandler = onNotificationAction;

  final NotificationPlatform _platform;
  NotificationPlatform get platform => _platform;
  void Function(int?)? onFamilyAction;
  void Function(int?)? onReceivedReminderAction;
  int? _pendingReceivedReminderId;
  bool _pendingReceivedReminderInvalid = false;

  int? consumeReceivedReminderId() {
    final id = _pendingReceivedReminderId;
    _pendingReceivedReminderId = null;
    return id;
  }

  bool consumeInvalidReceivedReminder() {
    final invalid = _pendingReceivedReminderInvalid;
    _pendingReceivedReminderInvalid = false;
    return invalid;
  }

  Future<void> showReceivedReminder(int id, String body) async {
    final platform = _platform;
    if (platform is DoseReminderNotificationPlatform) {
      await (platform as DoseReminderNotificationPlatform)
          .showReceivedReminder(id, body);
    }
  }

  int? _pendingFamilyId;
  bool _pendingFamilyInvalid = false;
  bool consumeInvalidFamilyPayload() {
    final invalid = _pendingFamilyInvalid;
    _pendingFamilyInvalid = false;
    return invalid;
  }

  int? consumeFamilyId() {
    final id = _pendingFamilyId;
    _pendingFamilyId = null;
    return id;
  }

  Future<void> showFamily(int id, String body) async {
    final platform = _platform;
    if (platform is FamilyNotificationPlatform) {
      await (platform as FamilyNotificationPlatform).showFamily(id, body);
    }
  }

  Future<void> showMissedFamily(int id, String body) async {
    final platform = _platform;
    if (platform is MissedFamilyNotificationPlatform) {
      await (platform as MissedFamilyNotificationPlatform)
          .showMissedFamily(id, body);
    }
  }

  Future<void> showCatalogRemoved(int id, String body) async {
    final platform = _platform;
    if (platform is CatalogRemovalNotificationPlatform) {
      await (platform as CatalogRemovalNotificationPlatform)
          .showCatalogRemoved(id, body);
    }
  }

  Future<void> clearFamily() async {
    _pendingReceivedReminderId = null;
    _pendingReceivedReminderInvalid = false;
    _pendingFamilyId = null;
    _pendingFamilyInvalid = false;
    final platform = _platform;
    if (platform is FamilyNotificationPlatform) {
      await (platform as FamilyNotificationPlatform).clearFamily();
    }
    if (platform is DoseReminderNotificationPlatform) {
      await (platform as DoseReminderNotificationPlatform)
          .clearReceivedReminders();
    }
  }

  // Prefix phân luồng payload; cold start chỉ giữ ID chờ app gắn callback điều hướng.
  bool _handleFamily(String? raw) {
    if (raw != null && raw.startsWith('dose_reminder:')) {
      final id = familyNotificationId(raw.substring('dose_reminder:'.length));
      if (onReceivedReminderAction != null) {
        onReceivedReminderAction!(id);
      } else {
        _pendingReceivedReminderId = id;
        _pendingReceivedReminderInvalid = id == null;
      }
      return true;
    }
    if (raw == null || !raw.startsWith('family:')) return false;
    final id = familyNotificationId(raw.substring(7));
    if (onFamilyAction != null) {
      onFamilyAction!(id);
    } else {
      _pendingFamilyId = id;
      _pendingFamilyInvalid = id == null;
    }
    return true;
  }

  /// Callback chuyển tiếp payload khi người dùng bấm vào thông báo nhắc uống thuốc.
  final void Function(NotificationPayload payload)? onNotificationAction;
  void Function(NotificationPayload payload)? _actionHandler;
  void Function(NotificationPayload payload, String? actionId)?
      _actionResponseHandler;

  NotificationPayload? _pendingPayload;
  String? _pendingActionId;
  NotificationPayload? get pendingPayload => _pendingPayload;

  /// Đăng ký handler nhận hành động tương tác thông báo.
  /// Nếu có [pendingPayload] đang chờ từ cold start, lập tức gọi handler và xóa đệm.
  void setNotificationActionHandler(
    void Function(NotificationPayload payload)? handler,
  ) {
    _actionHandler = handler;
    if (handler != null && _pendingPayload != null) {
      final payload = _pendingPayload!;
      _pendingPayload = null;
      _pendingActionId = null;
      handler(payload);
    }
  }

  /// Đăng ký handler nhận cả [NotificationPayload] và `actionId` (ví dụ `take_dose`).
  void setNotificationActionResponseHandler(
    void Function(NotificationPayload payload, String? actionId)? handler,
  ) {
    _actionResponseHandler = handler;
    if (handler != null && _pendingPayload != null) {
      final payload = _pendingPayload!;
      final actionId = _pendingActionId;
      _pendingPayload = null;
      _pendingActionId = null;
      handler(payload, actionId);
    }
  }

  /// Tiêu thụ (consume) và xóa payload đang chờ.
  NotificationPayload? consumePendingPayload() {
    final payload = _pendingPayload;
    _pendingPayload = null;
    _pendingActionId = null;
    return payload;
  }

  /// Xin quyền hiển thị thông báo (Android 13+), không phụ thuộc FCM. Nền tảng không
  /// hỗ trợ thì coi như đã có quyền.
  Future<bool?> requestNotificationsPermission() async {
    final platform = _platform;
    if (platform is NotificationPermissionPlatform) {
      // NotificationPermissionPlatform không phải subtype nên không tự promote.
      return (platform as NotificationPermissionPlatform)
          .requestNotificationsPermission();
    }
    return true;
  }

  /// Yêu cầu cấp quyền full-screen intent trên Android 14+ (AC8).
  Future<bool?> requestFullScreenIntentPermission() async {
    return _platform.requestFullScreenIntentPermission();
  }

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  tz.Location? _location;

  /// Vị trí múi giờ đã được khởi tạo (luôn là Asia/Ho_Chi_Minh = UTC+7).
  tz.Location get location {
    final loc = _location;
    if (loc == null) {
      throw StateError('NotificationService has not been initialized');
    }
    return loc;
  }

  static const String reminderChannelId = 'drugtime_reminder_channel_v2';
  static const String reminderChannelName = 'Nhắc uống thuốc';
  static const String reminderChannelDescription =
      'Thông báo nhắc uống thuốc đúng giờ';

  /// Khởi tạo dịch vụ thông báo (idempotent: gọi nhiều lần không sinh lỗi).
  Future<void> init() async {
    if (_isInitialized) return;

    // Cố định múi giờ Asia/Ho_Chi_Minh theo CD7, không dùng múi giờ thiết bị.
    tz_data.initializeTimeZones();
    _location = tz.getLocation('Asia/Ho_Chi_Minh');

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _platform.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );

    final androidChannel = AndroidNotificationChannel(
      reminderChannelId,
      reminderChannelName,
      description: reminderChannelDescription,
      importance: Importance.max,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      vibrationPattern: ReminderSound.defaultVibrationPattern,
    );
    await _platform.createNotificationChannel(androidChannel);
    await _platform.createNotificationChannel(const AndroidNotificationChannel(
        missedFamilyChannelId, missedFamilyChannelName,
        importance: Importance.max));

    // Kiểm tra và đệm payload khi khởi động lạnh từ thông báo (cold start)
    final launchDetails = await _platform.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      final response = launchDetails?.notificationResponse;
      final raw = response?.payload;
      _handleFamily(raw);
      final payload = NotificationPayload.tryParse(raw);
      if (payload != null) {
        _dispatchPayload(payload, response?.actionId);
      }
    }

    _isInitialized = true;
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final rawPayload = response.payload;
    if (rawPayload == null) return;
    if (_handleFamily(rawPayload)) return;

    final payload = NotificationPayload.tryParse(rawPayload);
    if (payload != null) {
      _dispatchPayload(payload, response.actionId);
    }
  }

  void _dispatchPayload(NotificationPayload payload, String? actionId) {
    if (_actionResponseHandler != null) {
      _actionResponseHandler!(payload, actionId);
    } else if (_actionHandler != null) {
      _actionHandler!(payload);
    } else if (onNotificationAction != null) {
      onNotificationAction!(payload);
    } else {
      _pendingPayload = payload;
      _pendingActionId = actionId;
    }
  }
}
