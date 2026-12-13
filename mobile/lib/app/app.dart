import 'dart:async';
import 'dart:math' as math;
import '../features/consent/data/account_deletion_repository.dart';
import '../features/consent/data/account_deletion_status_store.dart';
import '../features/consent/presentation/screens/account_deletion_screen.dart';
import '../features/patient_monitor/data/patient_monitor_repository.dart';
import '../features/patient_monitor/presentation/patient_monitor_controller.dart';
import '../features/meal_suggestion/domain/repositories/allergy_profile_repository.dart';
import '../features/meal_suggestion/domain/repositories/meal_suggestion_repository.dart';
import '../features/meal_suggestion/data/meal_choice_store.dart';
import '../features/meal_suggestion/data/meal_widget_bridge.dart';
import '../features/meal_suggestion/data/repositories/in_memory_meal_suggestion_repository.dart';
import '../features/meal_suggestion/data/repositories/mock_allergy_profile_repository.dart';
import '../features/meal_suggestion/presentation/state/dietary_session.dart';
import '../features/meal_suggestion/presentation/state/meal_choice_controller.dart';
import '../features/meal_suggestion/presentation/state/meal_plan_controller.dart';
import '../features/meal_suggestion/presentation/state/meal_plan_scope.dart';
import '../features/meal_suggestion/presentation/screens/meal_suggestion_screen.dart';

import '../core/sync/schedule_sync_service.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/contracts/dose_outbox.dart';
import '../core/notification/notification_id.dart';
import '../core/notification/notification_service.dart';
import '../core/notification/reminder_scheduler.dart';
import '../core/notification/reminder_sync_coordinator.dart';
import '../core/notification/notification_preferences.dart';
import '../core/notification/reminder_alarm_controller.dart';
import '../core/notification/reminder_sound_controller.dart';
import '../core/platform/keyguard_service.dart';
import '../core/security/app_lock_controller.dart';
import '../core/security/app_lock_gate.dart';
import '../core/security/top_route_observer.dart';
import '../core/storage/local_db/local_medication_store.dart';
import '../core/storage/local_db/local_models.dart';
import '../features/home/presentation/home_schedule_controller.dart';
import '../features/adherence_history/domain/entities/adherence_history.dart';
import '../features/reminder/presentation/state/dose_reminder_controller.dart';
import '../core/sync/sync_engine.dart';
import '../features/adherence/domain/repositories/adherence_repository.dart';
import '../features/auth/presentation/state/auth_controller.dart';
import '../features/adherence_history/domain/repositories/adherence_history_repository.dart';
import '../features/adherence_history/presentation/state/adherence_history_controller.dart';
import '../features/notification_inbox/notification_inbox.dart';
import '../core/notification/device_token_coordinator.dart';
import '../core/notification/family_push_service.dart';
import '../core/notification/reminder_notification_scheduler.dart';
import '../features/family/presentation/state/family_alert_controller.dart';
import '../features/family/presentation/state/family_alert_scope.dart';
import '../features/consent/data/repositories/in_memory_consent_repository.dart';
import '../features/consent/domain/entities/consent.dart';
import '../features/consent/domain/repositories/consent_repository.dart';
import '../features/consent/presentation/state/consent_controller.dart';
import '../features/family/domain/entities/family_link_code.dart';
import '../features/family/domain/entities/family_link_code_failure.dart';
import '../features/family/domain/repositories/family_link_code_repository.dart';
import '../features/family/presentation/state/family_link_code_controller.dart';
import '../core/config/app_config.dart';
import '../features/family_link/data/repositories/in_memory_caregiver_repository.dart';
import '../features/family_link/data/repositories/in_memory_family_link_repository.dart';
import '../features/family_link/data/sources/invite_link_source.dart';
import '../features/family_link/domain/entities/link_code.dart';
import '../features/family_link/domain/repositories/caregiver_repository.dart';
import '../features/family_link/domain/repositories/family_link_repository.dart';
import '../features/family_link/presentation/state/family_link_scope.dart';
import '../features/family_link/presentation/state/incoming_requests_controller.dart';
import '../features/family_link/presentation/state/invite_link_controller.dart';
import '../features/medication/data/repositories/in_memory_medication_repository.dart';
import '../features/medication/domain/entities/medication.dart';
import '../features/medication/domain/repositories/medication_repository.dart';
import '../features/drug_food_warning/domain/repositories/food_interaction_repository.dart';
import '../features/interaction_check/data/repositories/interaction_history_store.dart';
import '../features/interaction_check/domain/entities/interaction_check_result.dart';
import '../features/interaction_check/domain/repositories/interaction_check_repository.dart';
import '../features/interaction_check/presentation/state/interaction_history_controller.dart';
import '../features/medication/presentation/state/medication_controller.dart';
import '../features/reminder/data/pending_reminder_group.dart';
import '../features/reminder/domain/entities/dose_reminder.dart';
import '../features/patient_dose_reminders/application/caregiver_reminder_launcher.dart';
import '../features/profile/domain/repositories/email_change_repository.dart';
import '../features/profile/domain/repositories/profile_repository.dart';
import '../features/profile/presentation/state/email_change_controller.dart';
import '../features/profile/data/repositories/secure_profile_avatar_preferences.dart';
import '../features/profile/domain/repositories/profile_avatar_preferences.dart';
import '../features/profile/data/repositories/cached_health_setup_repository.dart';
import '../features/profile/domain/repositories/health_setup_repository.dart';
import '../features/profile/presentation/state/profile_controller.dart';
import '../features/profile/presentation/state/health_setup_status_controller.dart';
import '../features/simple_mode/data/simple_mode_store.dart';
import '../features/simple_mode/domain/simple_mode_link.dart';
import '../features/simple_mode/presentation/state/simple_mode_controller.dart';
import '../features/simple_mode/presentation/widgets/simple_mode_feedback.dart';
import 'router.dart';
import 'app_shell.dart';
import '../core/utils/app_assets.dart';
import 'theme/app_theme.dart';
import 'theme/simple_mode_theme.dart';
import '../features/medication_capture/data/capture_services.dart';
import '../features/medication_capture/domain/ocr_ports.dart';
import '../features/medication_capture/presentation/state/capture_scope.dart';

class DrugTimeApp extends StatefulWidget {
  const DrugTimeApp({
    super.key,
    required this.authController,
    this.adherenceHistoryRepository,
    this.scheduleSource,
    this.medicationRepository,
    this.interactionCheckRepository,
    this.interactionHistoryStore,
    this.foodInteractionRepository,
    this.adherenceRepository,
    this.consentRepository,
    this.familyLinkCodeRepository,
    this.familyLinkRepository,
    this.caregiverRepository,
    this.inviteLinkSource,
    this.profileRepository,
    this.emailChangeRepository,
    this.healthSetupRepository,
    this.mealSuggestionRepository,
    this.allergyProfileRepository,
    this.mealChoiceStore,
    this.mealWidgetBridge,
    this.mealWidgetLinkSource,
    this.doseOutboxSyncEngine,
    this.localMedicationStore,
    this.doseOutbox,
    this.reminderScheduler,
    this.reminderSyncCoordinator,
    this.reminderSoundController,
    this.notificationPreferencesController,
    this.inboxReadStore,
    this.shouldAskReminderPermissions,
    this.keyguardPlatform,
    this.appLockController,
    this.clock,
    this.initialRoute,
    this.navigatorKey,
    this.scaffoldMessengerKey,
    this.notificationService,
    this.captureServices,
    this.ocrMatchingRepository,
    this.initialTab = AppTab.home,
    this.preview = false,
    this.familyAlertController,
    this.familyPushService,
    this.deviceTokenCoordinator,
    this.familyConnectivity,
    this.patientMonitorRepository,
    this.accountDeletionRepository,
    this.accountDeletionStatusStore,
    this.accountDeletionRecheck,
    this.simpleModeController,
    this.simpleModeFeedback,
  });

  /// Trạng thái đăng nhập; app chạy thật dựng với RemoteAuthRepository (xem main.dart).
  final AuthController authController;
  final SimpleModeController? simpleModeController;
  final SimpleModeFeedback? simpleModeFeedback;
  final AccountDeletionRepository? accountDeletionRepository;
  final AccountDeletionStatusStore? accountDeletionStatusStore;
  final ValueListenable<int>? accountDeletionRecheck;
  final AppTab initialTab;
  final bool preview;
  final AdherenceHistoryRepository? adherenceHistoryRepository;
  final ScheduleRemoteDataSource? scheduleSource;
  final FamilyAlertController? familyAlertController;
  final FamilyPushService? familyPushService;
  final DeviceTokenCoordinator? deviceTokenCoordinator;
  final ConnectivityMonitor? familyConnectivity;
  final PatientMonitorRepository? patientMonitorRepository;

  /// Cho phép test/bản build khác thay nguồn dữ liệu thuốc.
  final MedicationRepository? medicationRepository;
  final InteractionCheckRepository? interactionCheckRepository;
  final InteractionHistoryStore? interactionHistoryStore;
  final FoodInteractionRepository? foodInteractionRepository;

  /// Read-only family adherence history; supplied from Backend API on mobile.
  final AdherenceRepository? adherenceRepository;

  /// Không truyền thì dùng consent trong bộ nhớ đã đồng ý `health_data` (vào thẳng Trang chủ).
  final ConsentRepository? consentRepository;

  /// Cho phép test thay nguồn lấy mã liên kết; bản thật dùng Backend API.
  final FamilyLinkCodeRepository? familyLinkCodeRepository;

  /// Gửi yêu cầu theo dõi người thân. Không truyền thì dùng bản trong bộ nhớ (web, test).
  final FamilyLinkRepository? familyLinkRepository;

  /// Duyệt yêu cầu theo dõi và quản lý người giám sát (vai patient). Không truyền thì dùng bản
  /// trong bộ nhớ (web, test).
  final CaregiverRepository? caregiverRepository;

  /// Link mời mở app (Android App Links). Không truyền thì app không nhận link.
  final InviteLinkSource? inviteLinkSource;
  final ProfileRepository? profileRepository;
  final EmailChangeRepository? emailChangeRepository;
  final HealthSetupRepository? healthSetupRepository;

  /// Gợi ý bữa ăn (task 5.11); mặc định dữ liệu mẫu trong bộ nhớ.
  final MealSuggestionRepository? mealSuggestionRepository;

  /// Hồ sơ dị ứng cho gợi ý bữa ăn; mặc định mock (nối API hồ sơ sức khỏe ở task sau).
  final AllergyProfileRepository? allergyProfileRepository;

  /// Kho món đã chọn hôm nay; mặc định trong bộ nhớ (main.dart truyền bản lưu mã hóa).
  final MealChoiceStore? mealChoiceStore;

  /// Cầu nối widget "Thực đơn hôm nay" trên màn hình chính; mặc định không làm gì.
  final MealWidgetBridge? mealWidgetBridge;

  /// Link mở app từ widget "Thực đơn hôm nay"; không truyền thì app không nhận link widget.
  final MealWidgetLinkSource? mealWidgetLinkSource;
  final DoseOutboxSyncEngine? doseOutboxSyncEngine;

  /// Kho lưu trữ lịch và liều thuốc cục bộ (dùng tra cứu khi bấm thông báo).
  final LocalMedicationStore? localMedicationStore;

  /// Hàng đợi ghi nhận liều offline.
  final DoseOutbox? doseOutbox;

  /// Bộ điều phối hoãn/lên lịch nhắc.
  final ReminderScheduler? reminderScheduler;

  /// Đồng bộ lịch uống và lập lại nhắc khi có phiên hoặc khi sửa thuốc.
  final ReminderSyncCoordinator? reminderSyncCoordinator;

  /// Âm thanh nhắc (S08-4a); null thì màn S08-4a hiện chưa khả dụng.
  final ReminderSoundController? reminderSoundController;

  /// Tùy chọn màn Thông báo & Nhắc nhở; null thì màn đó hiện chưa khả dụng.
  final NotificationPreferencesController? notificationPreferencesController;

  /// Trạng thái đã đọc của màn "Thông báo"; mặc định lưu bằng SharedPreferences.
  final InboxReadStore? inboxReadStore;

  /// Chỉ xin quyền nhắc thuốc khi trả `true` (lần đầu sau khi cài); `null` thì luôn xin.
  final Future<bool> Function()? shouldAskReminderPermissions;

  /// Bộ kiểm tra trạng thái màn hình khóa.
  final KeyguardPlatform? keyguardPlatform;

  /// "Khóa ứng dụng" bằng Face ID / vân tay / mã khóa màn hình; null thì không khóa.
  final AppLockController? appLockController;

  /// Đồng hồ tiêm vào phục vụ test thời gian.
  final DateTime Function()? clock;

  /// Khóa hiển thị SnackBar toàn cục.
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  /// Ép route đầu (test). Không truyền thì chọn theo phiên đăng nhập.
  final String? initialRoute;

  /// Khóa điều hướng cấp cao nhất; cho phép test hoặc bên ngoài chủ động điều hướng.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Dịch vụ thông báo để tiếp nhận sự kiện click thông báo và điều hướng cold start.
  final NotificationService? notificationService;
  final CaptureServices? captureServices;
  final OcrMatchingRepository? ocrMatchingRepository;

  @override
  State<DrugTimeApp> createState() => _DrugTimeAppState();
}

class _DrugTimeAppState extends State<DrugTimeApp> with WidgetsBindingObserver {
  late final CaptureServices _captures = widget.captureServices ??
      CaptureServices.native(matching: widget.ocrMatchingRepository);

  StreamSubscription<bool>? _familyConnection;
  final _familyAdherenceAvailability = ValueNotifier<bool>(false);
  late final PatientMonitorController? _monitor =
      widget.patientMonitorRepository == null
          ? null
          : PatientMonitorController(widget.patientMonitorRepository!,
              clock: widget.clock);
  String? _tokenSession;
  String? _reminderUser;
  Future<void>? _clearingPreferences;
  late final NotificationPreferencesController _fallbackPreferences =
      NotificationPreferencesController(
          store: _MemoryReminderPreferencesStore())
        ..onRemindersChanged = _refreshReminders;
  bool _foreground = true, _online = true, _openingFamily = false;
  Timer? _expiryTimer;
  // Chỉ cho đọc cảnh báo khi phiên, hồ sơ, consent, mạng và foreground đều sẵn sàng.
  bool get _familyReady =>
      _sessionLoaded &&
      _auth.isAuthenticated &&
      !_auth.isSigningOut &&
      !_auth.needsProfile &&
      _consents.isLoaded &&
      _consents.hasHealthData &&
      !_consents.needsTerms &&
      _foreground &&
      _online;
  void _familyChanged() {
    final session = _auth.currentSession;
    final monitorReady = _sessionLoaded &&
        _auth.isAuthenticated &&
        !_auth.isSigningOut &&
        !_auth.needsProfile &&
        _consents.isLoaded &&
        !_consents.needsTerms &&
        _foreground &&
        _online;
    _monitor?.setSession(_auth.isAuthenticated ? session?.userId : null,
        available: monitorReady);
    final ready = _familyReady;
    _familyAdherenceAvailability.value = ready;
    widget.familyAlertController?.setSession(
        _auth.isAuthenticated ? session?.sessionKey : null,
        ready: ready);
    if (_auth.isAuthenticated &&
        !_auth.isSigningOut &&
        _foreground &&
        _online &&
        widget.deviceTokenCoordinator?.blocksRegistration != true &&
        session != null &&
        _tokenSession != session.sessionKey) {
      // Khóa theo sessionKey: access token đổi mỗi lần refresh nhưng vẫn là một phiên.
      _tokenSession = session.sessionKey;
      widget.familyPushService?.allow();
      unawaited(widget.deviceTokenCoordinator
          ?.activate(session)
          .catchError((Object e) {
        if (_auth.currentSession?.sessionKey == session.sessionKey) {
          _tokenSession = null;
        }
        if (mounted) {
          _scaffoldMessengerKey.currentState?.showSnackBar(const SnackBar(
              content: Text(
                  'Chưa bật được cảnh báo đẩy. Mở lại ứng dụng để thử lại')));
        }
      }));
      _expiryTimer?.cancel();
      // Hạn refresh trượt theo lần dùng: tới mốc thì đọc lại phiên đã lưu rồi mới quyết.
      _expiryTimer = Timer(
          session.refreshExpiresAt.difference(DateTime.now()), () {
        if (mounted &&
            _auth.currentSession?.sessionKey == session.sessionKey) {
          unawaited(_auth.checkSessionExpiry().catchError((Object _) {}));
        }
      });
    }
    // Không chờ mạng: offline vẫn lập nhắc từ lịch đã lưu trên máy (QD-33).
    if (_auth.isAuthenticated &&
        !_auth.isSigningOut &&
        session != null &&
        _reminderUser != session.userId) {
      _reminderUser = session.userId;
      unawaited(_activateReminders(session.userId));
    }
    if (!_auth.isAuthenticated) {
      _reminderUser = null;
      _tokenSession = null;
      _expiryTimer?.cancel();
      if (_wasAuthenticated) widget.familyPushService?.clear();
    }
    if (ready) _openPendingFamily();
  }

  // Q1: xin quyền toàn màn hình cùng lúc xin quyền thông báo, khi phiên được kích hoạt.
  Future<void> _activateReminders(String userId) async {
    if (await _shouldAskPermissions()) await _askReminderPermissions();
    try {
      await _clearingPreferences;
    } on Exception catch (e) {
      debugPrint('Không dọn được tùy chọn nhắc cũ: $e');
    }
    try {
      // Nạp tùy chọn rung/nhắc trước để lần tạo channel đầu tiên dùng đúng cờ vibrate.
      await (widget.notificationPreferencesController ?? _fallbackPreferences)
          .load();
    } on Exception catch (e) {
      debugPrint('Không đọc được tùy chọn nhắc: $e');
    }
    try {
      // AC7: âm đã chọn bị xóa từ ngoài app thì về chuông mặc định khi mở app.
      await widget.reminderSoundController?.load();
    } on Exception catch (e) {
      debugPrint('Không đọc được âm nhắc đã chọn: $e');
    }
    await widget.reminderSyncCoordinator?.refresh(userId);
  }

  Future<bool> _shouldAskPermissions() async {
    try {
      return await widget.shouldAskReminderPermissions?.call() ?? true;
    } on Exception catch (e) {
      debugPrint('Không đọc được cờ đã xin quyền: $e');
      return false;
    }
  }

  Future<void> _askReminderPermissions() async {
    final notifications = widget.notificationService;
    try {
      await notifications?.requestNotificationsPermission();
    } on Exception catch (e) {
      debugPrint('Không xin được quyền thông báo: $e');
    }
    try {
      await notifications?.requestFullScreenIntentPermission();
    } on Exception catch (e) {
      debugPrint('Không xin được quyền thông báo toàn màn hình: $e');
    }
  }

  Widget _withReminderSound(Widget child) {
    final sounds = widget.reminderSoundController;
    final prefs =
        widget.notificationPreferencesController ?? _fallbackPreferences;
    final withScheduler = ReminderSchedulerScope(
      scheduler: widget.reminderScheduler,
      child: child,
    );
    final withPrefs = NotificationPreferencesScope(
      controller: prefs,
      child: withScheduler,
    );
    return sounds == null
        ? withPrefs
        : ReminderSoundScope(controller: sounds, child: withPrefs);
  }

  void _refreshReminders() {
    final user = _reminderUser;
    if (user != null) {
      unawaited(widget.reminderSyncCoordinator?.refresh(user));
    }
  }

  // Tap cold start giữ lại ID tới khi qua các cổng sẵn sàng và navigator đã được dựng.
  void _openPendingFamily() {
    final push = widget.familyPushService;
    if (!_familyReady || push == null || !push.hasPending || _openingFamily) {
      return;
    }
    _openingFamily = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingFamily = false;
      if (!mounted || !_familyReady || !push.hasPending) return;
      final id = push.pendingId;
      final receivedReminder = push.pendingIsReminder;
      push.consume();
      if (id == null) {
        _scaffoldMessengerKey.currentState?.showSnackBar(const SnackBar(
            content: Text('Cảnh báo không còn khả dụng. Vui lòng mở hộp thư')));
      }
      final monitor = _monitor;
      if (receivedReminder && id != null && monitor != null) {
        unawaited(_openCaregiverReminder(monitor, id));
        return;
      }
      _navigatorKey.currentState?.pushNamed(
          receivedReminder
              ? AppRoutes.receivedReminders
              : id == null
                  ? AppRoutes.familyAlerts
                  : AppRoutes.familyAlertDetail,
          arguments: id);
    });
  }

  /// P1: lời nhắc từ người thân mở màn nhắc toàn phần nếu liều chưa ghi nhận và lịch có
  /// trên máy; còn lại mở hộp thư lời nhắc như trước.
  Future<void> _openCaregiverReminder(
      PatientMonitorController monitor, int id) async {
    final user = _auth.currentSession?.userId;
    CaregiverReminderLaunch launch;
    try {
      launch = await CaregiverReminderLauncher(
              repository: monitor.reminders.repository,
              store: widget.localMedicationStore)
          .prepare(id);
    } catch (error, stack) {
      // Lỗi chưa lường trước: vẫn mở hộp thư để người bệnh xem được lời nhắc, và báo lỗi.
      FlutterError.reportError(FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'caregiver reminder',
          context: ErrorDescription('while preparing reminder $id')));
      launch = OpenReceivedReminder(id, 'unexpected_error');
    }
    // Phiên đổi (đăng xuất / đổi tài khoản) trong lúc chờ: không mở lời nhắc của phiên cũ.
    if (!mounted ||
        !_auth.isAuthenticated ||
        _auth.currentSession?.userId != user) {
      return;
    }
    final navigator = _navigatorKey.currentState;
    switch (launch) {
      case OpenDoseReminder(:final group, :final sender):
        navigator?.pushNamed(AppRoutes.doseReminder,
            arguments: DoseReminderRouteArguments(
              group: group,
              outbox: widget.doseOutbox ?? _FallbackDoseOutbox(),
              scheduler:
                  widget.reminderScheduler ?? _FallbackReminderScheduler(),
              clock: widget.clock,
              keyguardPlatform: widget.keyguardPlatform,
              sender: sender,
            ));
      case OpenReceivedReminder(:final reminderId):
        navigator?.pushNamed(AppRoutes.receivedReminders,
            arguments: reminderId);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(widget.appLockController?.onLifecycle(state));
    _foreground = state == AppLifecycleState.resumed;
    // Xóa nội dung khỏi RAM khi app ra nền; lần mở lại phải đọc quyền từ server.
    if (!_foreground) widget.familyAlertController?.clear();
    if (_foreground && _auth.currentSession?.isExpired == true) {
      unawaited(_auth.checkSessionExpiry().catchError((Object _) {}));
    } else if (_foreground && _auth.isAuthenticated) {
      // Quay lại app: gửi hàng chờ liều và checkpoint (task 3.19).
      unawaited(widget.doseOutboxSyncEngine?.syncNow());
      // Liều có thể đã được ghi ngoài app (thông báo): tồn kho cần tải lại.
      _medications.markStale();
    }
    if (_foreground) {
      unawaited(_incomingRequests.load());
    }
    _familyChanged();
  }

  late final GlobalKey<NavigatorState> _navigatorKey =
      widget.navigatorKey ?? GlobalKey<NavigatorState>();
  late final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      widget.scaffoldMessengerKey ?? GlobalKey<ScaffoldMessengerState>();

  late final InteractionHistoryController _interactionHistory =
      InteractionHistoryController(
    widget.interactionHistoryStore ?? MemoryInteractionHistoryStore(),
    clock: widget.clock,
  );

  void _recordInteractionCheck({
    required String patientId,
    required InteractionCheckResult result,
    required List<String> medicationNames,
  }) {
    unawaited(
      _interactionHistory.recordCheck(
        patientId: patientId,
        result: result,
        medicationNames: medicationNames,
      ),
    );
  }

  late final MedicationController _medications = MedicationController(
    widget.medicationRepository ?? InMemoryMedicationRepository(),
    interactionCheckRepository: widget.interactionCheckRepository,
    foodInteractionRepository: widget.foodInteractionRepository,
    onChanged: _refreshReminders,
    onInteractionChecked: _recordInteractionCheck,
  );

  late final ConsentController _consents = ConsentController(
    widget.consentRepository ?? InMemoryConsentRepository(),
  );

  late final FamilyLinkCodeController _familyLinkCode =
      FamilyLinkCodeController(
    widget.familyLinkCodeRepository ?? _UnavailableFamilyLinkCodeRepository(),
  );

  late final FamilyLinkRepository _familyLinks =
      widget.familyLinkRepository ?? InMemoryFamilyLinkRepository();
  late final CaregiverRepository _caregivers =
      widget.caregiverRepository ?? InMemoryCaregiverRepository();
  late final IncomingRequestsController _incomingRequests =
      IncomingRequestsController(_caregivers);
  final InviteLinkController _invites = InviteLinkController();
  late final MealPlanController _mealPlan = MealPlanController(
    repository:
        widget.mealSuggestionRepository ?? InMemoryMealSuggestionRepository(),
    allergyRepository:
        widget.allergyProfileRepository ?? MockAllergyProfileRepository(),
  );
  late final MealChoiceController _mealChoices = MealChoiceController(
    store: widget.mealChoiceStore ?? MemoryMealChoiceStore(),
    bridge: widget.mealWidgetBridge ?? const NoopMealWidgetBridge(),
  );
  StreamSubscription<Uri>? _inviteLinks;

  AuthController get _auth => widget.authController;
  late final NotificationInboxController _inbox = NotificationInboxController(
      widget.inboxReadStore ??
          (widget.preview
              ? MemoryInboxReadStore()
              : SharedPreferencesInboxReadStore()));
  late final AdherenceHistoryController _history = AdherenceHistoryController(
    widget.adherenceHistoryRepository,
    scheduleSource: widget.scheduleSource ??
        (widget.preview && widget.medicationRepository != null
            ? _PreviewScheduleSource(widget.medicationRepository!)
            : null),
    clock: widget.clock,
  );
  late final ProfileController _profiles = ProfileController(
      widget.profileRepository,
      widget.preview
          ? _MemoryProfileAvatarPreferences()
          : SecureProfileAvatarPreferences());
  late final EmailChangeController _emailChange =
      EmailChangeController(widget.emailChangeRepository);
  late final HealthSetupStatusController _healthSetup =
      HealthSetupStatusController(widget.healthSetupRepository);
  late final HomeScheduleController _homeSchedule = HomeScheduleController(
    widget.adherenceHistoryRepository,
    widget.scheduleSource ??
        (widget.preview && widget.medicationRepository != null
            ? _PreviewScheduleSource(widget.medicationRepository!)
            : null),
    _confirmHomeDose,
    clock: widget.clock,
  );
  late final SimpleModeController _simpleMode = widget.simpleModeController ??
      SimpleModeController(store: MemorySimpleModeStore());
  late final SimpleModeFeedback _simpleModeFeedback =
      widget.simpleModeFeedback ?? const SystemSimpleModeFeedback();

  void _updateHomeAccess() {
    _homeSchedule.setAccess(
      _auth.isAuthenticated ? _auth.currentSession?.userId : null,
      // Chưa tải được consent (mất mạng, server đang thức dậy) không phải là bị từ chối:
      // vẫn gọi API, PEP ở server quyết định mỗi request và trả 403 nếu đã rút (CD bất biến 2, 4).
      _consents.isLoaded ? _consents.hasHealthData : true,
    );
  }

  Future<HomeConfirmation> _confirmHomeDose(
      String patient, HistoryDose dose) async {
    bool hasAccess() =>
        mounted &&
        _auth.isAuthenticated &&
        _auth.currentSession?.userId == patient &&
        _consents.hasHealthData;
    final outbox = widget.doseOutbox;
    if (!hasAccess() || outbox == null) return HomeConfirmation.failed;
    final item = DoseReminderItem(
      medicationScheduleId: dose.scheduleId,
      scheduledAt: dose.scheduledAt.toUtc(),
      medicationName: dose.medicationName,
      dosageText: '',
      instruction: '',
    );
    final controller = DoseReminderController(
      group: DoseReminderGroup([item]),
      outbox: outbox,
      scheduler: widget.reminderScheduler ?? _FallbackReminderScheduler(),
      clock: widget.clock,
    );
    try {
      if (!await controller.confirmItem(item)) return HomeConfirmation.failed;
      final record = controller.recordOf(item)!;
      if (!hasAccess()) return HomeConfirmation.failed;
      await widget.doseOutboxSyncEngine?.syncNow();
      if (!hasAccess()) return HomeConfirmation.failed;
      final status = await outbox
          .watchStatus(record.clientUuid)
          .first
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      final state = status ?? record.syncState;
      // Server đã trừ tồn kho: lần vào Thuốc của tôi tải lại.
      if (state == DoseLogSyncState.synced) _medications.markStale();
      return switch (state) {
        DoseLogSyncState.synced => HomeConfirmation.synced,
        DoseLogSyncState.failed => HomeConfirmation.failed,
        DoseLogSyncState.pendingUpload => HomeConfirmation.pending,
      };
    } finally {
      controller.dispose();
    }
  }

  String? _profileUser;
  bool _hadHealthConsent = false;
  bool _hadAiMeal = false;

  void _onConsentChanged() {
    // Thu hồi gợi ý bữa ăn: xóa thực đơn trong bộ nhớ và món đã chọn (AC12, AC14c).
    final aiMeal = _consents.isGranted(ConsentPurpose.aiMeal);
    if (_hadAiMeal && !aiMeal && _consents.isLoaded) {
      _mealPlan.reset();
      unawaited(_mealChoices.clear());
    }
    if (_consents.isLoaded) _hadAiMeal = aiMeal;
    final granted = _consents.hasHealthData;
    if (_hadHealthConsent && !granted) {
      _profiles.revoke();
      _healthSetup.clear();
      _history.revoke();
    }
    if (!_hadHealthConsent && granted) _history.allowFreshRead();
    _hadHealthConsent = granted;
    _updateHomeAccess();
    _familyChanged();
  }

  bool _sessionLoaded = false;
  bool _wasAuthenticated = false;

  @override
  void initState() {
    super.initState();
    final initialUserId =
        _auth.isAuthenticated ? _auth.currentSession?.userId : null;
    _history.setPatient(initialUserId);
    unawaited(_interactionHistory.setPatient(initialUserId));
    if (widget.captureServices != null ||
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) {
      unawaited(_captures.initialize().catchError((Object e) {
        _captures.cleanupError = 'Chưa khởi tạo được kho ảnh an toàn.';
      }));
    }
    WidgetsBinding.instance.addObserver(this);
    widget.reminderSoundController?.onSoundChanged = _refreshReminders;
    widget.notificationPreferencesController?.onRemindersChanged =
        _refreshReminders;
    widget.familyPushService?.addListener(_openPendingFamily);
    widget.notificationService?.onFamilyAction =
        (id) => widget.familyPushService?.offer(id == null ? null : '$id');
    widget.notificationService?.onReceivedReminderAction = (id) =>
        widget.familyPushService?.offerReminder(id == null ? null : '$id');
    final receivedReminderId =
        widget.notificationService?.consumeReceivedReminderId();
    final invalidReceived =
        widget.notificationService?.consumeInvalidReceivedReminder() ?? false;
    if (receivedReminderId != null) {
      widget.familyPushService?.offerReminder('$receivedReminderId');
    }
    if (invalidReceived) widget.familyPushService?.offerReminder(null);
    final pendingId = widget.notificationService?.consumeFamilyId();
    final invalidFamily =
        widget.notificationService?.consumeInvalidFamilyPayload() ?? false;
    if (pendingId != null) widget.familyPushService?.offer('$pendingId');
    if (invalidFamily) widget.familyPushService?.offer(null);
    _familyConnection =
        widget.familyConnectivity?.onlineChanges.listen((online) {
      _online = online;
      if (!online) widget.familyAlertController?.clear();
      _familyChanged();
    });
    final syncEngine = widget.doseOutboxSyncEngine;
    if (syncEngine != null) unawaited(syncEngine.start());
    _auth.addListener(_onAuthChanged);
    _simpleMode.addListener(_onSimpleModeChanged);
    _setupNotificationHandling();
    _consents.addListener(_onConsentChanged);
    // Link chỉ được giữ chờ; AppShell mở màn nhập mã khi người dùng đã đăng nhập xong.
    _inviteLinks = widget.inviteLinkSource?.links.listen(_handleIncomingUri);
    _mealLinks = widget.mealWidgetLinkSource?.links.listen(_offerMealLink);
    unawaited(widget.mealWidgetLinkSource?.initial().then((link) {
      if (link != null) _offerMealLink(link);
    }));
    unawaited(_loadSession());
  }

  SimpleModeLink? _pendingSimpleModeLink;
  ({NotificationPayload payload, String? actionId})? _pendingNotificationAction;

  void _handleIncomingUri(Uri uri) {
    final simpleLink = SimpleModeLink.parse(uri);
    if (simpleLink != null) {
      _offerSimpleModeLink(simpleLink);
      return;
    }
    if (uri.scheme == 'drugtime' && uri.host == 'meal') return;
    _invites.offer(
      code: linkCodeFromInviteUri(uri, host: AppConfig.inviteLinkHost),
    );
  }

  void _offerSimpleModeLink(SimpleModeLink link) {
    _pendingSimpleModeLink = link;
    unawaited(_consumeSimpleModeLink());
  }

  Future<void> _consumeSimpleModeLink() async {
    final link = _pendingSimpleModeLink;
    if (link == null || !_sessionLoaded || !_auth.isAuthenticated) return;
    if (_navigatorKey.currentState == null) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => unawaited(_consumeSimpleModeLink()))
        ..scheduleFrame();
      return;
    }
    _pendingSimpleModeLink = null;
    switch (link) {
      case SimpleModeHomeLink():
        await _simpleMode.setEnabled(true);
        if (!mounted) return;
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      case SimpleModeReminderLink():
        await _handleNotificationPayload(
          NotificationPayload(
            medicationScheduleId: link.scheduleId,
            scheduledAt: link.scheduledAt,
          ),
        );
    }
  }

  StreamSubscription<MealWidgetLink>? _mealLinks;
  MealWidgetLink? _pendingMealLink;

  /// Chạm widget: mở màn gợi ý ở đúng bữa. Chưa đăng nhập thì giữ chờ tới khi đăng nhập (AC14d).
  void _offerMealLink(MealWidgetLink link) {
    _pendingMealLink = link;
    _consumeMealLink();
  }

  void _consumeMealLink() {
    final link = _pendingMealLink;
    if (link == null || !_sessionLoaded || !_auth.isAuthenticated) return;
    void push() =>
        _navigatorKey.currentState?.pushNamed(AppRoutes.mealSuggestion,
            arguments: MealRouteArgs(initialMeal: link.meal));
    _pendingMealLink = null;
    if (_navigatorKey.currentState != null) {
      push();
      return;
    }
    // Lần mở app đầu: Navigator chưa dựng xong, đợi khung hình kế.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => push())
      ..scheduleFrame();
  }

  void _setupNotificationHandling() {
    widget.notificationService?.setNotificationActionResponseHandler(
      (payload, actionId) async {
        await _handleNotificationPayload(payload, actionId: actionId);
      },
    );
  }

  void _consumePendingNotificationAction() {
    final pending = _pendingNotificationAction;
    if (pending == null || !_sessionLoaded || !_auth.isAuthenticated) return;
    if (_navigatorKey.currentState == null) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _consumePendingNotificationAction())
        ..scheduleFrame();
      return;
    }
    _pendingNotificationAction = null;
    unawaited(
      _handleNotificationPayload(pending.payload, actionId: pending.actionId),
    );
  }

  /// Mốc giờ của màn nhắc đang mở (hoặc đang chuẩn bị mở).
  DateTime? _openReminderAt;

  /// Full-screen intent và lần chạm thông báo cùng giờ chỉ mở một màn nhắc.
  Future<void> _handleNotificationPayload(
    NotificationPayload payload, {
    String? actionId,
  }) async {
    if (!_sessionLoaded ||
        !_auth.isAuthenticated ||
        _navigatorKey.currentState == null) {
      _pendingNotificationAction = (payload: payload, actionId: actionId);
      return;
    }
    if (actionId == ReminderNotificationScheduler.actionTakeDose) {
      await _handleTakeDoseAction(payload);
      return;
    }
    final at = payload.scheduledAt;
    if (_openReminderAt?.isAtSameMomentAs(at) ?? false) return;
    _openReminderAt = at;
    try {
      await _openDoseReminder(payload);
    } finally {
      if (identical(_openReminderAt, at)) _openReminderAt = null;
    }
  }

  Future<void> _handleTakeDoseAction(NotificationPayload payload) async {
    unawaited(widget.reminderSoundController?.stopAlarm());
    final outbox = widget.doseOutbox ?? _FallbackDoseOutbox();
    final scheduler = widget.reminderScheduler ?? _FallbackReminderScheduler();
    final now = (widget.clock ?? DateTime.now)();
    await outbox.enqueue(
      medicationScheduleId: payload.medicationScheduleId,
      scheduledAt: payload.scheduledAt,
      takenAt: now,
    );
    await scheduler.cancelOccurrence(
      scheduleId: payload.medicationScheduleId,
      medicationScheduleId: payload.medicationScheduleId,
      scheduledAt: payload.scheduledAt,
    );
    unawaited(widget.doseOutboxSyncEngine?.syncNow());
    if (_simpleMode.enabled) {
      await _simpleModeFeedback.confirmSuccess();
    }
    if (!mounted) return;
    _scaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('Đã ghi nhận đã uống thuốc.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openDoseReminder(NotificationPayload payload) async {
    final args = await _reminderArguments(payload, notify: true);
    if (args == null) return;
    await _navigatorKey.currentState
        ?.pushNamed(_reminderRoute, arguments: args);
  }

  String get _reminderRoute => _simpleMode.enabled
      ? AppRoutes.simpleDoseReminder
      : AppRoutes.doseReminder;

  /// Dựng tham số màn nhắc từ thông báo; `null` khi không còn liều nào để nhắc.
  ///
  /// Đọc trạng thái khóa máy trước để màn nhắc hiện ngay, không qua vòng chờ.
  Future<DoseReminderRouteArguments?> _reminderArguments(
    NotificationPayload payload, {
    required bool notify,
  }) async {
    final store = widget.localMedicationStore;
    if (store == null) return null;
    final result = await loadPendingReminderGroup(store, payload);
    final group = switch (result) {
      PendingReminderFound(:final group) => group,
      PendingReminderScheduleMissing() => null,
      PendingReminderAllRecorded() => null,
    };
    if (group == null) {
      if (notify) {
        _scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
          content: Text(result is PendingReminderScheduleMissing
              ? 'Lịch uống thuốc không còn tồn tại.'
              : 'Các liều thuốc này đã được ghi nhận.'),
          duration: const Duration(seconds: 3),
        ));
      }
      return null;
    }
    final keyguard = widget.keyguardPlatform ?? const DefaultKeyguardPlatform();
    final sounds = widget.reminderSoundController;
    final prefs =
        widget.notificationPreferencesController ?? _fallbackPreferences;
    final alarm = sounds == null
        ? null
        : ReminderAlarmController(
            native: sounds.native,
            soundProvider: () => sounds.selected,
            vibrateProvider: () => prefs.reminders.vibrate,
            onLog: debugPrint,
          );
    return DoseReminderRouteArguments(
      group: group,
      outbox: widget.doseOutbox ?? _FallbackDoseOutbox(),
      scheduler: widget.reminderScheduler ?? _FallbackReminderScheduler(),
      clock: widget.clock,
      keyguardPlatform: widget.keyguardPlatform,
      initialLocked: await keyguard.isKeyguardLocked(),
      alarm: alarm,
    );
  }

  /// Màn nhắc dựng làm route đầu khi app được mở từ thông báo nhắc (khởi động lạnh).
  DoseReminderRouteArguments? _launchReminder;

  Future<DoseReminderRouteArguments?> _launchReminderArguments() async {
    final pending = _pendingNotificationAction;
    if (pending == null ||
        pending.actionId == ReminderNotificationScheduler.actionTakeDose ||
        _startRoute != AppRoutes.home) {
      return null;
    }
    // Không dựng được (lịch đã xóa, đã ghi đủ): để luồng thường báo bằng snackbar.
    final args = await _reminderArguments(pending.payload, notify: false);
    if (args != null) _pendingNotificationAction = null;
    return args;
  }

  Future<void> _loadSession() async {
    await _auth.initSession();
    // Đọc cài đặt khóa và Simple Mode trước khi dựng app để khởi động lạnh vào thẳng đúng màn.
    await widget.appLockController?.load(signedIn: _auth.isAuthenticated);
    await _simpleMode.load();
    final launch = await _launchReminderArguments();
    if (!mounted) return;
    setState(() {
      _launchReminder = launch;
      _sessionLoaded = true;
      _wasAuthenticated = _auth.isAuthenticated;
      _profileUser =
          _auth.isAuthenticated ? _auth.currentSession?.userId : null;
    });
    _history.setPatient(_profileUser);
    unawaited(_interactionHistory.setPatient(_profileUser));
    unawaited(_profiles.setAccount(_profileUser));
    _bindMeals(_profileUser);
    _consumeMealLink();
    unawaited(_consumeSimpleModeLink());
    _consumePendingNotificationAction();
    unawaited(_captures.bindSession(
        _auth.isAuthenticated ? _auth.currentSession?.sessionKey : null));
    if (_auth.isAuthenticated) {
      unawaited(_medications.load());
      unawaited(_incomingRequests.load());
    }
    _updateHomeAccess();
    _familyChanged();
  }

  void _onAuthChanged() {
    if (!_sessionLoaded) return;
    _updateHomeAccess();
    unawaited(_captures.bindSession(
        _auth.isAuthenticated ? _auth.currentSession?.sessionKey : null));
    final authenticated = _auth.isAuthenticated;
    final user = authenticated ? _auth.currentSession?.userId : null;
    final switchedUser = user != _profileUser;
    if (switchedUser && _profileUser != null) {
      final prefs =
          widget.notificationPreferencesController ?? _fallbackPreferences;
      _clearingPreferences = prefs.clear();
    }
    _familyChanged();
    if (switchedUser) {
      _history.setPatient(user);
      unawaited(_interactionHistory.setPatient(user));
      unawaited(_profiles.setAccount(user));
      _emailChange.reset();
      _healthSetup.clear();
      // Đăng xuất / đổi tài khoản: bỏ danh mục đã cache (QD-35, QD-41).
      if (widget.healthSetupRepository
          case final CachedHealthSetupRepository catalog) {
        catalog.clear();
      }
      _profileUser = user;
      // Hạn chế ăn uống khai trong phiên không được sang tài khoản khác (task 5.11).
      DietarySession.instance.clear();
      _bindMeals(user);
    }
    unawaited(widget.appLockController?.onAuthChanged(signedIn: authenticated));
    if (_wasAuthenticated && !authenticated) {
      _medications.clear();
      _consents.clear();
      _familyLinkCode.clear();
      _invites.clear();
      _navigatorKey.currentState
          ?.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    } else if (!_wasAuthenticated && authenticated) {
      if (_topRoute.topRoute.value == AppRoutes.login) {
        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
          _auth.needsProfile ? AppRoutes.completeProfile : AppRoutes.home,
          (_) => false,
        );
      }
      _consumeMealLink();
      unawaited(_consumeSimpleModeLink());
      _consumePendingNotificationAction();
      unawaited(_medications.load());
      unawaited(_incomingRequests.load());
      unawaited(widget.doseOutboxSyncEngine?.syncNow());
    } else if (switchedUser && authenticated) {
      _medications.clear();
      _consents.clear();
      _navigatorKey.currentState
          ?.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
      unawaited(_consumeSimpleModeLink());
      _consumePendingNotificationAction();
      unawaited(_medications.load());
      unawaited(_incomingRequests.load());
    }
    _wasAuthenticated = authenticated;
  }

  /// Thực đơn hôm nay và món đã chọn theo tài khoản; đăng xuất thì xóa cả hai (AC12, AC13).
  void _bindMeals(String? user) {
    if (user == null) {
      _mealPlan.signOut();
      unawaited(_mealChoices.signOut());
    } else {
      _mealPlan.bind(user);
      unawaited(_mealChoices.bind(user));
    }
  }

  String get _startRoute {
    if (widget.initialRoute case final route?) return route;
    if (!_auth.isAuthenticated) return AppRoutes.login;
    return _auth.needsProfile ? AppRoutes.completeProfile : AppRoutes.home;
  }

  @override
  void dispose() {
    unawaited(_captures.invalidate());
    if (widget.captureServices == null) _captures.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _expiryTimer?.cancel();
    unawaited(_familyConnection?.cancel());
    _familyAdherenceAvailability.dispose();
    _topRoute.topRoute.dispose();
    _monitor?.dispose();
    unawaited(widget.familyConnectivity?.dispose());
    widget.familyPushService?.removeListener(_openPendingFamily);
    widget.notificationService?.onFamilyAction = null;
    widget.notificationService?.onReceivedReminderAction = null;
    unawaited(widget.deviceTokenCoordinator?.dispose());
    _auth.removeListener(_onAuthChanged);
    _simpleMode.removeListener(_onSimpleModeChanged);
    _consents.removeListener(_onConsentChanged);
    _profiles.dispose();
    _emailChange.dispose();
    _healthSetup.dispose();
    _homeSchedule.dispose();
    _history.dispose();
    _inbox.dispose();
    _fallbackPreferences.dispose();
    final syncEngine = widget.doseOutboxSyncEngine;
    if (syncEngine != null) unawaited(syncEngine.dispose());
    _medications.dispose();
    _interactionHistory.dispose();
    _consents.dispose();
    _familyLinkCode.dispose();
    _incomingRequests.dispose();
    unawaited(_inviteLinks?.cancel());
    unawaited(_mealLinks?.cancel());
    _invites.dispose();
    _mealPlan.dispose();
    _mealChoices.dispose();
    if (widget.simpleModeController == null) _simpleMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScope(
      controller: _auth,
      child: InteractionHistoryScope(
        controller: _interactionHistory,
        child: MedicationScope(
          controller: _medications,
          child: ConsentScope(
            controller: _consents,
            child: FamilyLinkCodeScope(
              controller: _familyLinkCode,
              child: FamilyLinkScope(
                repository: _familyLinks,
                caregivers: _caregivers,
                invites: _invites,
                incomingRequests: _incomingRequests,
                monitor: _monitor,
                child: _withReminderSound(EmailChangeScope(
                  controller: _emailChange,
                  child: ProfileScope(
                    controller: _profiles,
                    child: HealthSetupStatusScope(
                      controller: _healthSetup,
                      child: AdherenceHistoryScope(
                        controller: _history,
                        child: NotificationInboxScope(
                          controller: _inbox,
                          child: HomeScheduleScope(
                            controller: _homeSchedule,
                            child: MealPlanScope(
                              plan: _mealPlan,
                              choices: _mealChoices,
                              child: SimpleModeScope(
                                controller: _simpleMode,
                                child: AnimatedSwitcher(
                                  duration: MediaQuery.maybeDisableAnimationsOf(
                                              context) ??
                                          false
                                      ? Duration.zero
                                      : const Duration(milliseconds: 380),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.985,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                  child: _sessionLoaded
                                      ? KeyedSubtree(
                                          key: const ValueKey('main-app'),
                                          child: _buildApp(),
                                        )
                                      : const _SessionLoadingApp(
                                          key: ValueKey('session-loading'),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Route<dynamic>? _route(RouteSettings settings) => onGenerateRoute(
        settings,
        initialTab: widget.initialTab,
        preview: widget.preview,
        adherenceRepository: widget.adherenceRepository,
        healthSetupRepository: widget.healthSetupRepository,
        familyAdherenceAvailability: _familyAdherenceAvailability,
        localMedicationStore: widget.localMedicationStore,
        doseOutbox: widget.doseOutbox,
        reminderScheduler: widget.reminderScheduler,
        syncEngine: widget.doseOutboxSyncEngine,
        simpleModeFeedback: _simpleModeFeedback,
        clock: widget.clock,
      );

  final _topRoute = TopRouteObserver();

  Widget _withAppLock(Widget child) {
    final lock = widget.appLockController;
    if (lock == null) return child;
    return AppLockGate(
      controller: lock,
      topRoute: _topRoute.topRoute,
      // Màn nhắc liều trên màn hình khóa đã có cổng riêng (Q2).
      exemptRoutes: const {
        AppRoutes.doseReminder,
        AppRoutes.simpleDoseReminder,
      },
      onSignOut: _auth.signOut,
      child: child,
    );
  }

  void _onSimpleModeChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildApp() {
    final app = MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'DrugTime',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _LockedScrollBehavior(),
      builder: (context, child) => MediaQuery.withNoTextScaling(
          child: _withAppLock(AccountDeletionScope(
              repository: widget.accountDeletionRepository,
              statusStore: widget.accountDeletionStatusStore,
              connectivity: widget.familyConnectivity,
              recheckNotifier: widget.accountDeletionRecheck,
              clock: widget.clock,
              child: AccountDeletionGate(
                  child: CaptureScope(services: _captures, child: child!))))),
      theme: _simpleMode.enabled ? buildSimpleModeTheme() : buildAppTheme(),
      themeAnimationDuration: Duration.zero,
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      initialRoute: _startRoute,
      navigatorObservers: [familyAdherenceRouteObserver, _topRoute],
      onGenerateRoute: _route,
      // Một route đầu; mở từ thông báo nhắc thì thêm màn nhắc ngay trên Trang chủ.
      onGenerateInitialRoutes: (name) {
        final launch = _launchReminder;
        _launchReminder = null;
        return [
          _route(RouteSettings(name: name))!,
          if (launch != null)
            _route(RouteSettings(name: _reminderRoute, arguments: launch))!,
        ];
      },
    );
    final alerts = widget.familyAlertController;
    return alerts == null
        ? app
        : FamilyAlertScope(controller: alerts, child: app);
  }
}

/// Scrolling stops hard at the edges: no Android 12+ stretch or iOS bounce, so an
/// over-pulled card never balloons over its neighbours.
class _LockedScrollBehavior extends MaterialScrollBehavior {
  const _LockedScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}

class _SessionLoadingApp extends StatelessWidget {
  const _SessionLoadingApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: (context, child) =>
            MediaQuery.withNoTextScaling(child: child!),
        home: const _SessionLoadingScreen(),
      );
}

class _SessionLoadingScreen extends StatefulWidget {
  const _SessionLoadingScreen();

  @override
  State<_SessionLoadingScreen> createState() => _SessionLoadingScreenState();
}

class _SessionLoadingScreenState extends State<_SessionLoadingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still != _still || (!_still && !_entrance.isAnimating && _entrance.value == 0)) {
      _still = still;
      if (_still) {
        _entrance.value = 1;
        _bob.stop();
      } else {
        _entrance.forward();
        if (!_bob.isAnimating) {
          _bob.repeat(reverse: true);
        }
      }
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(fade);

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFE6F4F1),
              AppColors.canvas,
              AppColors.canvas,
            ],
            stops: [0.0, 0.42, 1.0],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(AppAssets.logo, width: 52, height: 52),
                  ),
                  const SizedBox(height: 36),
                  AnimatedBuilder(
                    animation: _bob,
                    builder: (context, child) {
                      final t = _still ? 0.5 : _bob.value;
                      final dy = _still ? 0.0 : -6.0 * math.sin(t * math.pi);
                      final scale =
                          _still ? 1.0 : 0.98 + 0.04 * math.sin(t * math.pi);
                      return Transform.translate(
                        offset: Offset(0, dy),
                        child: Transform.scale(scale: scale, child: child),
                      );
                    },
                    child: Image.asset(AppAssets.mascotRunning,
                        width: 140, height: 140, fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 28),
                  const SizedBox(
                      width: 180, child: LinearProgressIndicator(minHeight: 4)),
                  const SizedBox(height: 28),
                  Semantics(
                      liveRegion: true,
                      child: const Text('Đang khởi động DrugTime…')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnavailableFamilyLinkCodeRepository implements FamilyLinkCodeRepository {
  @override
  Future<FamilyLinkCode> fetch() => Future.error(
        const FamilyLinkCodeFailure(FamilyLinkCodeFailureKind.unavailable),
      );
}

class _FallbackDoseOutbox implements DoseOutbox {
  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async {
    return LocalDoseLog(
      clientUuid: 'fallback-${DateTime.now().microsecondsSinceEpoch}',
      medicationScheduleId: medicationScheduleId,
      scheduledAt: scheduledAt,
      takenAt: takenAt,
      status: DoseLogStatus.taken,
      syncState: DoseLogSyncState.pendingUpload,
      localUpdatedAt: DateTime.now().toUtc(),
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
      const Stream.empty();

  @override
  Future<void> dispose() async {}
}

class _FallbackReminderScheduler implements ReminderScheduler {
  @override
  Future<void> snooze({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime remindAt,
  }) async {}

  @override
  Future<void> cancelOccurrence({
    int? scheduleId,
    int? medicationScheduleId,
    required DateTime scheduledAt,
  }) async {}

  @override
  Future<void> cancelAllForSchedule(int scheduleId) async {}
}

/// Adapts the preview medication store to the same calendar input as the API.
class _PreviewScheduleSource implements ScheduleRemoteDataSource {
  const _PreviewScheduleSource(this.repository);

  final MedicationRepository repository;

  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules({
    required String patientId,
  }) async {
    final medications = await repository.fetchAll();
    return [
      for (final (index, medication) in medications.indexed)
        if (medication.status == MedicationStatus.active)
          for (final (slot, time) in medication.times.indexed)
            LocalMedicationSchedule(
              id: -(index * 10 + slot + 1),
              patientUserId: patientId,
              userMedicationId: -(index + 1),
              medicationId: -(index + 1),
              medicationName: medication.name,
              quantityPerDose: medication.dosePerIntake.toString(),
              dosesPerDay: medication.times.length,
              intakeTime: time.format(),
              daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
              reminderEnabled: medication.reminderEnabled,
              effectiveFrom: DateTime.utc(1),
              serverSyncedAt: DateTime.utc(1),
            ),
    ];
  }
}

class _MemoryReminderPreferencesStore implements ReminderPreferencesStore {
  ReminderPreferences _value = const ReminderPreferences();

  @override
  Future<ReminderPreferences> read() async => _value;

  @override
  Future<void> write(ReminderPreferences preferences) async =>
      _value = preferences;

  @override
  Future<void> clear() async => _value = const ReminderPreferences();
}

class _MemoryProfileAvatarPreferences implements ProfileAvatarPreferences {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String userId) async => _values[userId];

  @override
  Future<void> write(String userId, String assetPath) async {
    _values[userId] = assetPath;
  }
}
