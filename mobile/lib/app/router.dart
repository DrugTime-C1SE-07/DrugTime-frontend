import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../features/consent/presentation/screens/account_deletion_screen.dart';
import '../features/family_link/presentation/screens/share_and_link_screen.dart';
import '../features/patient_monitor/presentation/patient_monitor_screen.dart';
import '../features/patient_dose_reminders/presentation/received_reminders_screen.dart';
import '../features/medication_capture/presentation/screens/scan_medication_screen.dart';

import '../core/contracts/dose_outbox.dart';
import '../core/notification/reminder_scheduler.dart';
import '../core/storage/local_db/local_medication_store.dart';
import '../core/sync/sync_engine.dart';
import '../features/simple_mode/presentation/screens/simple_mode_home_screen.dart';
import '../features/simple_mode/presentation/screens/simple_mode_reminder_screen.dart';
import '../features/simple_mode/presentation/state/simple_mode_controller.dart';
import '../features/simple_mode/presentation/widgets/simple_mode_feedback.dart';
import '../features/adherence/domain/repositories/adherence_repository.dart';
import '../features/adherence/presentation/screens/family_adherence_screen.dart';
import '../features/consent/presentation/screens/consent_screen.dart';
import '../features/consent/presentation/screens/legal_document_screen.dart';
import '../features/consent/presentation/screens/privacy_settings_screen.dart';
import '../features/consent/presentation/widgets/consent_gate.dart';
import '../features/consent/presentation/widgets/legal_texts.dart';
import '../features/family/presentation/screens/family_link_code_screen.dart';
import '../features/family/presentation/screens/family_alert_inbox_screen.dart';
import '../features/family/presentation/screens/family_alert_detail_screen.dart';
import '../features/auth/presentation/state/auth_controller.dart';
import '../features/family/domain/entities/family_alert.dart';
import '../features/family_link/presentation/screens/caregivers_screen.dart';
import '../features/family_link/presentation/screens/enter_link_code_screen.dart';
import '../features/family_link/presentation/screens/link_consent_confirmation_screen.dart';
import '../features/family_link/presentation/screens/link_request_result_screen.dart';
import '../features/family_link/presentation/screens/scan_link_qr_screen.dart';
import '../features/family_link/presentation/screens/share_invite_link_screen.dart';
import '../features/family_link/presentation/state/link_request_controller.dart';
import '../features/medication/data/repositories/in_memory_medication_repository.dart';
import '../features/medication/domain/entities/medication.dart';
import '../features/medication/presentation/screens/add_medication_screen.dart';
import '../features/medication/presentation/screens/edit_medication_screen.dart';
import '../features/medication/presentation/screens/medication_detail_screen.dart';
import '../features/reminder/domain/entities/dose_reminder.dart';
import '../features/reminder/presentation/screens/dose_reminder_screen.dart';
import '../features/reminder/presentation/widgets/lockscreen_privacy_gate.dart';
import '../features/auth/presentation/screens/complete_profile_screen.dart';
import '../features/auth/presentation/screens/email_otp_screen.dart';
import '../features/auth/presentation/screens/login_mobile_screen.dart';
import '../features/auth/presentation/screens/phone_otp_screen.dart';
import 'app_shell.dart';
import '../features/profile/presentation/screens/profile_screen.dart';
import '../features/profile/presentation/screens/personal_profile_screen.dart';
import '../features/profile/presentation/screens/email_change_screen.dart';
import '../features/profile/presentation/screens/medical_profile_screen.dart';
import '../features/profile/presentation/screens/physiological_state_screen.dart';
import '../features/profile/presentation/screens/health_profile_intro_screen.dart';
import '../features/profile/domain/repositories/health_setup_repository.dart';
import '../features/profile/presentation/screens/health_setup_screen.dart';
import '../core/motion/shared_axis.dart';
import '../features/profile/presentation/widgets/health_setup_motion.dart';
import 'theme/app_theme.dart';
import '../features/meal_suggestion/presentation/screens/meal_suggestion_screen.dart';
import '../features/profile/presentation/screens/notification_preferences_screen.dart';
import '../features/profile/presentation/screens/reminder_sound_screen.dart';
import '../features/profile/presentation/screens/profile_settings_screen.dart';
import '../features/profile/presentation/screens/help_screen.dart';
import '../features/interaction_check/presentation/screens/interaction_history_screen.dart';
import '../features/family_link/presentation/screens/invite_caregiver_screen.dart';
import '../features/notification_inbox/notification_inbox_screen.dart';
import '../features/profile/presentation/state/health_setup_controller.dart';

enum HomeEntry { profileCompleted }

enum PersonalScheduleEntry { open }

abstract final class AppRoutes {
  static const shareAndLink = '/profile/share-and-link';
  static const patientMonitor = '/family/patient';
  static const receivedReminders = '/dose-reminders/received';
  static const profileInvite = '/profile/invite';
  static const profileNotifications = '/profile/notifications';
  static const notificationInbox = '/notifications';
  static const profileReminderSound = '/profile/notifications/sound';
  static const profileHelp = '/profile/help';
  static const profileSettings = '/profile/settings';
  static const accountDeletion = '/profile/settings/delete-account';
  static const familyAlerts = '/family/alerts';
  static const familyAlertDetail = '/family/alerts/detail';
  static const home = '/';
  static const addMedication = '/medications/add';
  static const scanMedication = '/medications/scan';
  static const medicationDetail = '/medications/detail';
  static const editMedication = '/medications/edit';
  static const interactionHistory = '/medications/interactions/history';
  static const login = '/login';
  static const otpPhone = '/login/otp/phone';
  static const otpEmail = '/login/otp/email';
  static const completeProfile = '/onboarding/profile';
  static const consent = '/onboarding/consent';
  static const privacySettings = '/settings/privacy';
  static const termsOfService = '/legal/terms';
  static const privacyPolicy = '/legal/privacy';
  static const doseReminder = '/reminders/dose';
  static const simpleMode = '/simple-mode';
  static const simpleDoseReminder = '/simple-mode/reminder';
  static const profile = '/profile';
  static const personalProfile = '/profile/personal';
  static const emailChange = '/profile/email-change';
  static const medicalProfile = '/profile/medical';
  static const physiologicalState = '/profile/physiological-state';
  static const healthProfileIntro = '/onboarding/health-profile';
  static const healthSetup = '/onboarding/health-profile/setup';
  static const caregivers = '/profile/caregivers';
  static const familyMyCode = '/family/my-code';
  static const familyScanCode = '/family/follow/scan';
  static const familyEnterCode = '/family/follow/enter';
  static const familyLinkResult = '/family/follow/result';
  static const familyShareLink = '/family/share-link';
  static const linkConsentConfirmation = '/family/requests/confirm';
  static const familyAdherence = '/family/adherence';
  // Task 5.11: gợi ý bữa ăn (nút "Dumi AI") và route khai dị ứng (tạm là màn giữ chỗ).
  static const mealSuggestion = '/meal-suggestions';
  static const allergyDeclaration = '/profile/allergies';
}

final RouteObserver<PageRoute<dynamic>> familyAdherenceRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

class FamilyAdherenceRouteArgs {
  const FamilyAdherenceRouteArgs({
    required this.patientId,
    this.patientName,
  });

  final String patientId;
  final String? patientName;
}

final _patientUuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

Route<dynamic>? onGenerateRoute(
  RouteSettings settings, {
  AppTab initialTab = AppTab.home,
  bool preview = false,
  AdherenceRepository? adherenceRepository,
  HealthSetupRepository? healthSetupRepository,
  ValueListenable<bool>? familyAdherenceAvailability,
  LocalMedicationStore? localMedicationStore,
  DoseOutbox? doseOutbox,
  ReminderScheduler? reminderScheduler,
  DoseOutboxSyncEngine? syncEngine,
  SimpleModeFeedback? simpleModeFeedback,
  DateTime Function()? clock,
}) {
  return switch (settings.name) {
    AppRoutes.accountDeletion => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => AuthScope.of(context).isAuthenticated
            ? const AccountDeletionScreen()
            : const LoginMobileScreen()),
    AppRoutes.shareAndLink => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const ShareAndLinkScreen()),
    AppRoutes.patientMonitor => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => PatientMonitorScreen(
            patientId: settings.arguments is String
                ? settings.arguments! as String
                : '')),
    AppRoutes.receivedReminders => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ReceivedRemindersScreen(
            reminderId:
                settings.arguments is int ? settings.arguments! as int : null)),
    AppRoutes.profileInvite => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const InviteCaregiverScreen()),
    AppRoutes.notificationInbox => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const NotificationInboxScreen()),
    AppRoutes.profileNotifications => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const NotificationPreferencesScreen()),
    AppRoutes.profileReminderSound => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ReminderSoundScreen(
              draftVibrationEnabled: settings.arguments is bool
                  ? settings.arguments! as bool
                  : null,
            )),
    AppRoutes.profileHelp => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const HelpScreen()),
    AppRoutes.interactionHistory => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const InteractionHistoryScreen()),
    AppRoutes.profileSettings => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ProfileSettingsScreen(
            args: settings.arguments is ProfileSettingsArgs
                ? settings.arguments as ProfileSettingsArgs
                : null)),
    AppRoutes.scanMedication => MaterialPageRoute<Medication>(
        settings: settings,
        fullscreenDialog: true,
        builder: (_) => const ScanMedicationScreen(),
      ),
    // Kiểm auth/consent cả khi đi vào từ push hoặc điều hướng trực tiếp tới route.
    AppRoutes.familyAlerts => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => AuthScope.of(context).isAuthenticated
            ? const ConsentGate(child: FamilyAlertInboxScreen())
            : const LoginMobileScreen()),
    AppRoutes.familyAlertDetail => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final id = settings.arguments;
          if (!AuthScope.of(context).isAuthenticated) {
            return const LoginMobileScreen();
          }
          if (id is! int || familyNotificationId('$id') == null) {
            return const Scaffold(
                body: Center(child: Text('Cảnh báo không còn khả dụng')));
          }
          return ConsentGate(child: FamilyAlertDetailScreen(id: id));
        }),
    AppRoutes.profile => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const Scaffold(body: ProfileScreen())),
    AppRoutes.personalProfile => MaterialPageRoute<void>(
        settings: settings, builder: (_) => const PersonalProfileScreen()),
    AppRoutes.emailChange => MaterialPageRoute<String?>(
        settings: settings,
        builder: (_) => EmailChangeScreen(
          currentEmail: switch (settings.arguments) {
            EmailChangeArgs(:final currentEmail) => currentEmail,
            final String email => email,
            _ => null,
          },
        ),
      ),
    AppRoutes.medicalProfile => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            MedicalProfileScreen(repository: healthSetupRepository)),
    AppRoutes.physiologicalState => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            PhysiologicalStateScreen(repository: healthSetupRepository)),
    AppRoutes.healthProfileIntro => healthSetupPageRoute<void>(
        settings: settings, builder: (_) => const HealthProfileIntroScreen()),
    AppRoutes.healthSetup => healthSetupPageRoute<bool>(
        settings: settings,
        builder: (context) => AuthScope.of(context).isAuthenticated
            ? ConsentGate(
                child: HealthSetupScreen(
                  repository: healthSetupRepository,
                  onLeave: () {
                    final intro = settings.arguments;
                    final navigator = Navigator.of(context);
                    if (intro is ModalRoute<void> &&
                        intro.settings.name == AppRoutes.healthProfileIntro &&
                        intro.isActive &&
                        intro.navigator == navigator) {
                      navigator.removeRoute(intro);
                    }
                  },
                ),
              )
            : const LoginMobileScreen(),
      ),
    AppRoutes.caregivers => MaterialPageRoute<CaregiversScreenResult>(
        settings: settings, builder: (_) => const CaregiversScreen()),
    // Mọi đường vào Trang chủ đi qua cổng consent (chưa có health_data thì hiện màn đồng ý).
    AppRoutes.home => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ConsentGate(
          child: _HomeRouteBody(
            initialTab: settings.arguments == PersonalScheduleEntry.open
                ? AppTab.reminders
                : initialTab,
            showWelcome: settings.arguments == HomeEntry.profileCompleted,
            localMedicationStore: localMedicationStore,
            doseOutbox: doseOutbox,
            reminderScheduler: reminderScheduler,
            syncEngine: syncEngine,
            simpleModeFeedback: simpleModeFeedback,
            clock: clock,
          ),
        ),
      ),
    AppRoutes.simpleMode => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ConsentGate(
          child: _HomeRouteBody(
            initialTab: AppTab.home,
            showWelcome: false,
            localMedicationStore: localMedicationStore,
            doseOutbox: doseOutbox,
            reminderScheduler: reminderScheduler,
            syncEngine: syncEngine,
            simpleModeFeedback: simpleModeFeedback,
            clock: clock,
          ),
        ),
      ),
    AppRoutes.consent => MaterialPageRoute<bool>(
        settings: settings,
        builder: (_) => const ConsentScreen(),
      ),
    AppRoutes.privacySettings => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const PrivacySettingsScreen(),
      ),
    AppRoutes.termsOfService => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const LegalDocumentScreen(document: termsOfService),
      ),
    AppRoutes.privacyPolicy => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const LegalDocumentScreen(document: privacyPolicy),
      ),
    AppRoutes.addMedication => MaterialPageRoute<Medication>(
        settings: settings,
        builder: (_) => initialTab == AppTab.medications
            ? const AddMedicationScreen()
            : const ScanMedicationScreen(),
      ),
    // trượt hẳn từ phải theo lò xo nảy nhẹ (core/motion/shared_axis.dart)
    AppRoutes.medicationDetail => SpringSlidePageRoute<void>(
        settings: settings,
        builder: (_) {
          final medication = settings.arguments as Medication?;
          return MedicationDetailScreen(
            medication: medication ?? sampleMedications.first,
          );
        },
      ),
    AppRoutes.editMedication => MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (context) {
          final medication = settings.arguments as Medication?;
          return EditMedicationScreen(
            medication: medication ?? sampleMedications[1],
            reminderScheduler: ReminderSchedulerScope.maybeOf(context),
          );
        },
      ),
    AppRoutes.login => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const LoginMobileScreen(),
      ),
    AppRoutes.otpPhone => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          final target = settings.arguments as String?;
          return PhoneOtpScreen(phoneNumber: target);
        },
      ),
    AppRoutes.otpEmail => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          final target = settings.arguments as String?;
          return EmailOtpScreen(email: target);
        },
      ),
    AppRoutes.completeProfile => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const CompleteProfileScreen(),
      ),
    AppRoutes.doseReminder => _InstantRoute<DoseReminderResult>(
        settings: settings,
        fullscreenDialog: true,
        builder: (context) {
          final arguments = settings.arguments;
          if (arguments is! DoseReminderRouteArguments) {
            return const _InvalidDoseReminderRouteScreen();
          }
          final simpleEnabled =
              SimpleModeScope.maybeOf(context)?.enabled ?? false;
          return LockscreenPrivacyGate(
            platform: arguments.keyguardPlatform,
            clock: arguments.clock,
            arguments: arguments,
            child: simpleEnabled
                ? SimpleModeReminderScreen(
                    arguments: arguments,
                    feedback: simpleModeFeedback,
                  )
                : DoseReminderScreen(arguments: arguments),
          );
        },
      ),
    AppRoutes.simpleDoseReminder => _InstantRoute<DoseReminderResult>(
        settings: settings,
        fullscreenDialog: true,
        builder: (_) {
          final arguments = settings.arguments;
          if (arguments is! DoseReminderRouteArguments) {
            return const _InvalidDoseReminderRouteScreen();
          }
          return LockscreenPrivacyGate(
            platform: arguments.keyguardPlatform,
            clock: arguments.clock,
            arguments: arguments,
            child: SimpleModeReminderScreen(
              arguments: arguments,
              feedback: simpleModeFeedback,
            ),
          );
        },
      ),
    AppRoutes.familyMyCode => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const FamilyLinkCodeScreen(),
      ),
    AppRoutes.familyShareLink => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => preview
            ? const FamilyLinkCodeScreen()
            : const ShareInviteLinkScreen(),
      ),
    AppRoutes.familyScanCode => MaterialPageRoute<void>(
        settings: settings,
        fullscreenDialog: true,
        builder: (_) =>
            preview ? const EnterLinkCodeScreen() : const ScanLinkQrScreen(),
      ),
    AppRoutes.familyEnterCode => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => EnterLinkCodeScreen(
          args: settings.arguments as EnterLinkCodeArgs? ??
              const EnterLinkCodeArgs(),
        ),
      ),
    AppRoutes.familyLinkResult => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => LinkRequestResultScreen(
          outcome: settings.arguments as LinkSubmitOutcome? ??
              LinkSubmitOutcome.waiting,
        ),
      ),
    AppRoutes.linkConsentConfirmation => MaterialPageRoute<bool>(
        settings: settings,
        builder: (context) {
          final args = settings.arguments;
          if (args is! LinkConsentConfirmationArgs) {
            return const Scaffold(
              body: Center(child: Text('Yêu cầu không hợp lệ')),
            );
          }
          return LinkConsentConfirmationScreen(args: args);
        },
      ),
    AppRoutes.familyAdherence => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          final args = settings.arguments;
          if (args is! FamilyAdherenceRouteArgs ||
              !_patientUuid.hasMatch(args.patientId) ||
              adherenceRepository == null) {
            return const _InvalidFamilyAdherenceRouteScreen();
          }
          return FamilyAdherenceScreen(
            patientId: args.patientId,
            patientName: args.patientName,
            repository: adherenceRepository,
            availability: familyAdherenceAvailability,
          );
        },
      ),
    AppRoutes.mealSuggestion => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ConsentGate(
          // Thực đơn và món đã chọn nằm ở mức phiên (MealPlanScope trong app.dart).
          child: MealSuggestionScreen(
            initialMeal: switch (settings.arguments) {
              MealRouteArgs(:final initialMeal) => initialMeal,
              _ => null,
            },
            onDeclareAllergy: (context) => Navigator.of(context)
                .pushNamed<bool>(AppRoutes.allergyDeclaration),
          ),
        ),
      ),
    // Khai dị ứng từ Dumi AI: chỉ bước dị ứng của màn hồ sơ sức khỏe thật; lưu xong trả
    // `true` để Dumi đi tiếp (N7, AC12).
    AppRoutes.allergyDeclaration => healthSetupPageRoute<bool>(
        settings: settings,
        builder: (context) => ConsentGate(
          child: HealthSetupScreen(
            repository: healthSetupRepository,
            steps: const [HealthSetupStepKind.allergy],
          ),
        ),
      ),
    _ => null,
  };
}

class _HomeRouteBody extends StatelessWidget {
  const _HomeRouteBody({
    required this.initialTab,
    required this.showWelcome,
    this.localMedicationStore,
    this.doseOutbox,
    this.reminderScheduler,
    this.syncEngine,
    this.simpleModeFeedback,
    this.clock,
  });

  final AppTab initialTab;
  final bool showWelcome;
  final LocalMedicationStore? localMedicationStore;
  final DoseOutbox? doseOutbox;
  final ReminderScheduler? reminderScheduler;
  final DoseOutboxSyncEngine? syncEngine;
  final SimpleModeFeedback? simpleModeFeedback;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final simpleEnabled = SimpleModeScope.maybeOf(context)?.enabled ?? false;
    return AppShell(
      initialTab: initialTab,
      showWelcome: showWelcome,
      simpleHome: simpleEnabled
          ? SimpleModeHomeScreen(
              localMedicationStore: localMedicationStore,
              doseOutbox: doseOutbox,
              reminderScheduler: reminderScheduler,
              syncEngine: syncEngine,
              feedback: simpleModeFeedback,
              clock: clock,
            )
          : null,
    );
  }
}

class _InvalidFamilyAdherenceRouteScreen extends StatelessWidget {
  const _InvalidFamilyAdherenceRouteScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lịch sử tuân thủ')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Text(
              'Chưa thể mở lịch sử của người bệnh này.',
              style: AppTextStyles.body,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}

/// Safe fallback when a notification opens the route without typed arguments.
class _InvalidDoseReminderRouteScreen extends StatelessWidget {
  const _InvalidDoseReminderRouteScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhắc uống thuốc')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: AppColors.danger,
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Không thể mở thông tin liều thuốc.',
                style: AppTextStyles.bodyStrong,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Đóng'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Màn nhắc thuốc hiện ngay như báo thức, không trượt lên.
class _InstantRoute<T> extends MaterialPageRoute<T> {
  _InstantRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;
}
