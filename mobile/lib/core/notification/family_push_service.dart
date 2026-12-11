import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../features/family/domain/entities/family_alert.dart';
import '../sync/background_sync.dart';
import 'notification_service.dart' show showMissedFamilyInBackground;

/// Push ẩn "gõ cửa" của task 3.19: data message, không có khối notification. Push cảnh báo
/// người thân không có trường `type`.
const syncRequestPushType = 'sync_request';

bool isSyncRequest(Map<String, dynamic> data) =>
    data['type'] == syncRequestPushType;

/// Liều bỏ lỡ của người thân (bản data-only dành cho client mới): app tự hiện thông báo
/// full-screen. Backend gửi kèm bản notification không có `type` cho client cũ.
const missedDosePushType = 'missed_dose';

/// Thuốc đang dùng bị gỡ khỏi danh mục (QD-36). Nội dung chung; bấm vào chỉ mở app.
const catalogRemovedPushType = 'catalog_removed';

/// Android đọc cấu hình native từ google-services.json, không import file Dart cá nhân.
/// Thiếu cấu hình chỉ tắt push; các lỗi khởi tạo khác vẫn được báo ra.
Future<bool> initializeFamilyFirebase() async {
  try {
    await Firebase.initializeApp();
    return true;
  } on PlatformException catch (error) {
    final missingOptions = error.message
            ?.contains('Failed to load FirebaseOptions from resource.') ??
        false;
    if (!missingOptions) rethrow;
    debugPrint('Chưa có cấu hình Firebase Android; tắt thông báo push.');
    return false;
  }
}

// Cô lập SDK messaging để coordinator quản lý token độc lập với Firebase.
abstract class FamilyMessaging {
  Stream<String> get tokenRefresh;
  Future<String?> getToken();
  Future<void> deleteToken();
  Future<void> setAutoInit(bool enabled);
}

class AndroidFamilyMessaging implements FamilyMessaging {
  // The approved backend uses FCM registration tokens, not the SDK 17 FID protocol.
  // Keep the still-supported token API until that protocol is migrated separately.
  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;
  @override
  Future<String?> getToken() async {
    await FirebaseMessaging.instance.requestPermission();
    // ignore: deprecated_member_use
    return FirebaseMessaging.instance.getToken();
  }

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();
  @override
  Future<void> setAutoInit(bool enabled) =>
      FirebaseMessaging.instance.setAutoInitEnabled(enabled);
}

@pragma('vm:entry-point')
Future<void> familyPushBackgroundHandler(RemoteMessage message) async {
  if (isSyncRequest(message.data)) {
    // Isolate nền cần plugin (secure storage, SQLCipher) trước khi gửi hàng chờ và checkpoint.
    DartPluginRegistrant.ensureInitialized();
    await runBackgroundSync();
    return;
  }
  if (message.data['type'] == missedDosePushType) {
    DartPluginRegistrant.ensureInitialized();
    final id = familyNotificationId(message.data['notification_id']);
    if (id != null) await showMissedFamilyInBackground(id);
    return;
  }
  // The OS displays the remote notification. Do not fetch/store patient data in an isolate.
  familyNotificationId(message.data['notification_id']);
}

class FamilyPushService extends ChangeNotifier {
  FamilyPushService({
    required this.android,
    required this.showForeground,
    this.onSyncRequest,
    this.showReminderForeground,
    this.showCatalogRemovedForeground,
    this.showMissedForeground,
  });
  final bool android;
  final Future<void> Function(int, String) showForeground;
  final Future<void> Function(int, String)? showReminderForeground;

  /// Hiện thông báo chung khi app đang mở; nơi nối phải dùng payload không điều hướng.
  final Future<void> Function(int, String)? showCatalogRemovedForeground;

  /// Hiện thông báo full-screen cho `missed_dose` khi app đang mở.
  final Future<void> Function(int)? showMissedForeground;

  /// ID đã hiện bằng thông báo full-screen; bản notification kèm theo không được thay lại.
  final Set<int> _missedShown = {};

  /// Gọi khi nhận `sync_request` lúc app đang mở: đồng bộ hàng chờ liều rồi gửi checkpoint.
  final Future<Object?> Function()? onSyncRequest;
  final List<StreamSubscription<RemoteMessage>> _subscriptions = [];
  // Push chỉ giữ ID trong RAM; chi tiết luôn lấy qua API sau kiểm quyền.
  int? pendingId;
  bool pendingIsReminder = false;
  bool invalid = false;
  bool _accepting = true;
  bool _disposed = false;
  bool get hasPending => pendingId != null || invalid;

  Future<void> start() async {
    if (!android) return;
    _subscriptions.add(FirebaseMessaging.onMessage.listen((m) => unawaited(
        receive(m.data, foreground: true, body: m.notification?.body))));
    _subscriptions.add(
        FirebaseMessaging.onMessageOpenedApp.listen((m) => offerData(m.data)));
    // Thu tap lúc app bị đóng; app shell đợi phiên/consent trước khi mở chi tiết.
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (!_disposed && initial != null) offerData(initial.data);
  }

  Future<void> receive(Map<String, dynamic> data,
      {bool foreground = false, String? body}) async {
    if (!android || !_accepting) return;
    // Không phải cảnh báo người thân: không mở hộp thư, không hiện thông báo.
    if (isSyncRequest(data)) {
      await onSyncRequest?.call();
      return;
    }
    if (data['type'] == 'dose_reminder') {
      final id = familyNotificationId(data['reminder_id']);
      if (id == null) {
        offerReminder(null);
        return;
      }
      if (foreground) {
        await showReminderForeground?.call(
            id, 'Bạn có lời nhắc mới trên DrugTime');
      }
      return;
    }
    if (data['type'] == catalogRemovedPushType) {
      final id = familyNotificationId(data['notification_id']);
      if (foreground && id != null) {
        await showCatalogRemovedForeground?.call(
            id,
            body ??
                'Một thuốc trong danh sách của bạn có cập nhật danh mục quan trọng');
      }
      return;
    }
    if (data['type'] == missedDosePushType) {
      final id = familyNotificationId(data['notification_id']);
      if (foreground && id != null) {
        _missedShown.add(id);
        await showMissedForeground?.call(id);
      }
      return;
    }
    if (data['type'] != null) return;
    final id = familyNotificationId(data['notification_id']);
    if (id == null) {
      offer(null);
      return;
    }
    if (_missedShown.contains(id)) return;
    if (foreground) {
      await showForeground(id, body ?? 'Bạn có cảnh báo mới về người thân');
    }
  }

  void offer(Object? value) {
    if (!_accepting || _disposed) return;
    pendingId = familyNotificationId(value);
    pendingIsReminder = false;
    invalid = pendingId == null;
    notifyListeners();
  }

  void consume() {
    pendingId = null;
    invalid = false;
    pendingIsReminder = false;
  }

  void offerData(Map<String, dynamic> data) {
    if (data['type'] == 'dose_reminder') {
      offerReminder(data['reminder_id']);
    } else if (data['type'] == null) {
      offer(data['notification_id']);
    }
  }

  void offerReminder(Object? value) {
    if (!_accepting || _disposed) return;
    pendingId = familyNotificationId(value);
    pendingIsReminder = true;
    invalid = pendingId == null;
    notifyListeners();
  }

  // Đóng nhận tap cũ khi hết phiên; phiên mới phải gọi allow để nhận lại.
  void clear({bool accept = false}) {
    _missedShown.clear();
    consume();
    _accepting = accept;
  }

  void allow() {
    _accepting = true;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
