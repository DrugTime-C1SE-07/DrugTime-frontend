import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/notification/notification_id.dart';
import '../core/notification/notification_preferences.dart';
import '../core/notification/notification_service.dart';
import '../core/notification/reminder_alarm_controller.dart';
import '../core/notification/reminder_notification_scheduler.dart';
import '../core/notification/reminder_sound_controller.dart';
import '../core/notification/reminder_sound_native.dart';
import '../core/notification/reminder_sound_store.dart';
import '../core/platform/keyguard_service.dart';
import '../core/storage/local_db/local_db.dart';
import '../core/storage/local_db/local_medication_store.dart';
import '../core/storage/local_db/sqlite_dose_outbox.dart';
import '../core/storage/secure_storage.dart';
import '../core/sync/background_sync.dart';
import '../features/auth/data/sources/auth_session_store.dart';
import '../features/reminder/data/pending_reminder_group.dart';
import '../features/reminder/domain/entities/dose_reminder.dart';
import '../features/reminder/presentation/screens/dose_reminder_screen.dart';
import '../features/reminder/presentation/widgets/lockscreen_privacy_gate.dart';
import '../features/simple_mode/data/simple_mode_store.dart';
import '../features/simple_mode/presentation/screens/simple_mode_reminder_screen.dart';
import 'theme/app_theme.dart';
import 'theme/simple_mode_theme.dart';

const _keyguardChannel = MethodChannel('vn.drugtime.drugtime_mobile/keyguard');

/// Đóng hẳn task của màn nhắc riêng (Android `finishAndRemoveTask`).
Future<void> _finishReminderTask() async {
  try {
    await _keyguardChannel.invokeMethod<void>('finishReminder');
  } on Exception {
    await SystemNavigator.pop();
  }
}

/// Entrypoint khi Android mở app từ thông báo nhắc liều (khởi động lạnh): chỉ dựng màn nhắc,
/// không nạp Trang chủ, phiên API, Firebase hay đồng bộ lịch.
Future<void> runReminderLaunch() async {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService();
  await notifications.init();
  final payload = notifications.consumePendingPayload();
  // Đọc song song: mọi bước trước runApp đều là thời gian màn splash.
  final (session, preferences, simpleMode) = await (
    SecureAuthSessionStore().read(),
    SecureReminderPreferencesStore().read(),
    SharedPreferencesSimpleModeStore().readEnabled(),
  ).wait;
  // Chưa đăng nhập thì không có liều nào để hiện.
  if (payload == null || session == null) {
    await _finishReminderTask();
    return;
  }

  final localDb = LocalDb(SecureStorage());
  final store = SqliteLocalMedicationStore(localDb);
  final sounds = ReminderSoundController(
    store: SecureReminderSoundStore(),
    native: MethodChannelReminderSoundNative(),
    notifications: notifications.platform,
    targetPlatform: defaultTargetPlatform,
    vibrationEnabled: () => preferences.vibrate,
    onLog: debugPrint,
  );
  await sounds.load();
  final scheduler = ReminderNotificationScheduler(
    platform: notifications.platform,
    location: notifications.location,
    targetPlatform: defaultTargetPlatform,
    soundChannel: () => sounds.selected,
    preferences: () => preferences,
  );
  const keyguard = DefaultKeyguardPlatform();

  Future<DoseReminderRouteArguments?> argumentsFor(
      NotificationPayload payload) async {
    final pending = await loadPendingReminderGroup(store, payload);
    if (pending is! PendingReminderFound) return null;
    return DoseReminderRouteArguments(
      group: pending.group,
      outbox: SqliteDoseOutbox(localDb: localDb),
      scheduler: scheduler,
      initialLocked: await keyguard.isKeyguardLocked(),
      alarm: ReminderAlarmController(
        native: sounds.native,
        soundProvider: () => sounds.selected,
        vibrateProvider: () => preferences.vibrate,
        onLog: debugPrint,
      ),
    );
  }

  final arguments = await argumentsFor(payload);
  if (arguments == null) {
    await _finishReminderTask();
    return;
  }

  runApp(ReminderLaunchApp(
    arguments: arguments,
    simpleMode: simpleMode,
    onDone: (result) async {
      if (result == DoseReminderResult.confirmed ||
          result == DoseReminderResult.skipped) {
        // Ẩn màn trước, gửi liều vừa ghi trong nền; lỗi thì outbox gửi lại khi mở app.
        await keyguard.moveTaskToBack();
        await runBackgroundSync()
            .timeout(const Duration(seconds: 8), onTimeout: () => false)
            .catchError((Object _) => false);
      }
      await _finishReminderTask();
    },
  ));
}

/// App tối giản chỉ chứa màn nhắc liều; đóng màn là đóng task.
class ReminderLaunchApp extends StatelessWidget {
  const ReminderLaunchApp({
    super.key,
    required this.arguments,
    required this.simpleMode,
    required this.onDone,
  });

  final DoseReminderRouteArguments arguments;
  final bool simpleMode;
  final Future<void> Function(DoseReminderResult? result) onDone;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'DrugTime',
        debugShowCheckedModeBanner: false,
        theme: simpleMode ? buildSimpleModeTheme() : buildAppTheme(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) =>
            MediaQuery.withNoTextScaling(child: child!),
        home: _ReminderPage(
          arguments: arguments,
          simpleMode: simpleMode,
          onDone: onDone,
        ),
      );
}

/// Đặt màn nhắc lên trên một trang nền: màn tự `pop(result)` khi xong như trong app chính.
class _ReminderPage extends StatefulWidget {
  const _ReminderPage({
    required this.arguments,
    required this.simpleMode,
    required this.onDone,
  });

  final DoseReminderRouteArguments arguments;
  final bool simpleMode;
  final Future<void> Function(DoseReminderResult? result) onDone;

  @override
  State<_ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends State<_ReminderPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final arguments = widget.arguments;
    final result = await Navigator.of(context).push<DoseReminderResult>(
      PageRouteBuilder(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => LockscreenPrivacyGate(
          platform: arguments.keyguardPlatform,
          clock: arguments.clock,
          arguments: arguments,
          child: widget.simpleMode
              ? SimpleModeReminderScreen(arguments: arguments)
              : DoseReminderScreen(arguments: arguments),
        ),
      ),
    );
    await widget.onDone(result);
  }

  // Nền cùng màu cảnh nhắc cho khung đầu, trước khi màn nhắc đẩy lên.
  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: AppColors.brandStrong);
}
