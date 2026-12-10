import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/core/notification/device_token_coordinator.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/screens/adherence_history_screen.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/family/presentation/state/family_alert_controller.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_caregiver_repository.dart';
import 'package:drugtime_mobile/features/family_link/domain/repositories/caregiver_repository.dart';
import 'package:drugtime_mobile/features/family_link/presentation/screens/family_tab_screen.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/notification/device_token_coordinator_test.dart'
    show Messaging, TokenStore;
import '../features/family/family_alert_controller_test.dart' show AlertRepo;
import '../features/medication_capture/ocr_controller_test.dart'
    show testServices;

Future<void> _pumpLoggedIn(WidgetTester tester,
    {CaregiverRepository? caregivers}) async {
  tester.view.physicalSize = const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(DrugTimeApp(
    caregiverRepository: caregivers,
    authController: AuthController(InMemoryAuthRepository(
      initialSession: AuthSession(
        userId: 'u-1',
        accessToken: 'app-token',
        expiresAt: DateTime.now().add(const Duration(days: 10)),
        profileComplete: true,
      ),
      simulatedDelay: Duration.zero,
    )),
    medicationRepository: InMemoryMedicationRepository(),
  ));
  await tester.pumpAndSettle();
  expect(find.byType(AppShell), findsOneWidget);
}

void main() {
  testWidgets('tab Lịch nhắc mở lịch sử tuân thủ, không dùng dữ liệu mẫu',
      (tester) async {
    await _pumpLoggedIn(tester);
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Lịch nhắc'));
    await tester.pumpAndSettle();
    expect(find.byType(AdherenceHistoryScreen), findsOneWidget);
    expect(find.byKey(const Key('history-title')), findsOneWidget);
    expect(
        find.text('Chưa có kết nối Backend để xem lịch sử.'), findsOneWidget);
  });
  testWidgets('AC24: tab Hồ sơ là ProfileScreen, không còn danh sách dev',
      (tester) async {
    await _pumpLoggedIn(tester);

    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Hồ sơ'));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.byKey(const Key('supervisors-tile')), findsOneWidget);
    expect(find.textContaining('UI Catalog'), findsNothing);
    expect(find.text('S00c · Màn hình Đăng nhập (OTP)'), findsNothing);
  });

  testWidgets('S08: menu cài đặt mở màn mới và giữ Đăng xuất', (tester) async {
    await _pumpLoggedIn(tester);
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Hồ sơ'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
    expect(find.text('Đăng xuất'), findsOneWidget);
    expect(find.textContaining('UI Catalog'), findsNothing);
  });

  testWidgets('tab Người thân là FamilyTabScreen', (tester) async {
    await _pumpLoggedIn(tester);

    await tester.tap(find.text('Người thân'));
    await tester.pumpAndSettle();

    expect(find.byType(FamilyTabScreen), findsOneWidget);
  });

  testWidgets('AC16: chuyển sang tab Người thân thì tải lại yêu cầu đang chờ',
      (tester) async {
    final caregivers = InMemoryCaregiverRepository();
    await _pumpLoggedIn(tester, caregivers: caregivers);

    // Bỏ qua các lần tải yêu cầu của shell khi khởi tạo.
    caregivers.calls.clear();

    await tester.tap(find.text('Người thân'));
    await tester.pumpAndSettle();
    expect(caregivers.calls, ['listPendingRequests']);

    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Trang chủ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Người thân'));
    await tester.pumpAndSettle();
    expect(caregivers.calls, ['listPendingRequests', 'listPendingRequests']);
  });

  testWidgets('AC20: Người giám sát trống → Mở tab Người thân về đúng tab',
      (tester) async {
    final caregivers = InMemoryCaregiverRepository();
    await _pumpLoggedIn(tester, caregivers: caregivers);
    caregivers.calls.clear();
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Hồ sơ'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('supervisors-tile')));
    await tester.tap(find.byKey(const Key('supervisors-tile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('caregivers-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('caregivers-open-family-tab')));
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 0);
    expect(bar.destinations.length, 4);
    expect(caregivers.calls, ['listCaregivers', 'listPendingRequests']);
  });

  testWidgets('selected pill stays inside bar for all four tabs',
      (tester) async {
    await _pumpLoggedIn(tester);
    for (final label in ['Trang chủ', 'Thuốc', 'Lịch nhắc', 'Hồ sơ']) {
      await tester.tap(find.byWidgetPredicate((widget) =>
          widget is NavigationDestination && widget.label == label));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(NavigationBar));
      final pill = tester.getRect(find.byKey(ValueKey('selected-nav-$label')));
      expect(pill.left, greaterThanOrEqualTo(bar.left));
      expect(pill.right, lessThanOrEqualTo(bar.right));
    }
  });

  testWidgets('nhãn của viên chọn hiển thị đủ chữ ở cả 4 tab', (tester) async {
    await _pumpLoggedIn(tester);
    for (final label in ['Trang chủ', 'Thuốc', 'Lịch nhắc', 'Hồ sơ']) {
      await tester.tap(find.byWidgetPredicate((widget) =>
          widget is NavigationDestination && widget.label == label));
      await tester.pumpAndSettle();
      final text = find.byKey(ValueKey('selected-nav-label-$label'));
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      expect(tester.widget<Text>(text).overflow, isNot(TextOverflow.ellipsis));
      // chữ được dựng đủ bề rộng tự nhiên: không bị ép, không cắt
      expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - .5),
          reason: label);
      final bar = tester.getRect(find.byType(NavigationBar));
      final pill = tester.getRect(find.byKey(ValueKey('selected-nav-$label')));
      expect(pill.left, greaterThanOrEqualTo(bar.left), reason: label);
      expect(pill.right, lessThanOrEqualTo(bar.right), reason: label);
    }
  });

  testWidgets('thanh điều hướng không cộng đệm đáy hai lần (không hở dưới icon)',
      (tester) async {
    tester.view.padding =
        FakeViewPadding(bottom: 34 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await _pumpLoggedIn(tester);
    expect(tester.getSize(find.byType(NavigationBar)).height, 68);
  });

  test('AC25: không còn route /dev-catalog', () {
    expect(onGenerateRoute(const RouteSettings(name: '/dev-catalog')), isNull);
  });

  group('phiên refresh (adhoc-20261209-jwt-session-revocation)', () {
    AuthSession session(String access, {Duration accessLeft = const Duration(minutes: 15)}) =>
        AuthSession(
          userId: 'u-1',
          accessToken: access,
          expiresAt: DateTime.now().add(accessLeft),
          refreshToken: 'r',
          refreshExpiresAt: DateTime.now().add(const Duration(days: 14)),
          sessionKey: 'key-1',
          profileComplete: true,
        );

    testWidgets(
        'access token refresh keeps captures, family alerts and session',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final captures = testServices();
      final alerts = _RecordingAlerts();
      final tokens = _CountingTokens();
      final auth = AuthController(
          _FreshRepository(session('app-token'), session('app-token-2')));
      await tester.pumpWidget(DrugTimeApp(
        authController: auth,
        captureServices: captures,
        familyAlertController: alerts,
        deviceTokenCoordinator: tokens,
        medicationRepository: InMemoryMedicationRepository(),
      ));
      await tester.pumpAndSettle();
      final epoch = captures.epoch;

      expect(await auth.refreshAccessToken('app-token'), 'app-token-2');
      await tester.pumpAndSettle();

      expect(auth.currentSession?.accessToken, 'app-token-2');
      expect(find.byType(AppShell), findsOneWidget);
      expect(captures.epoch, epoch);
      expect(captures.sessionKey, 'key-1');
      expect(alerts.sessions.whereType<String>().toSet(), {'key-1'});
      expect(tokens.activations, 1);
    });

    testWidgets('expiry timer follows refresh expiry, not access expiry',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = AuthController(InMemoryAuthRepository(
        initialSession:
            session('app-token', accessLeft: const Duration(seconds: -5)),
        simulatedDelay: Duration.zero,
      ));
      await tester.pumpWidget(DrugTimeApp(
        authController: auth,
        medicationRepository: InMemoryMedicationRepository(),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 1));

      expect(auth.isAuthenticated, isTrue);
      expect(find.byType(AppShell), findsOneWidget);
    });
  });
}

class _FreshRepository extends InMemoryAuthRepository {
  _FreshRepository(AuthSession initial, this.fresh)
      : super(initialSession: initial, simulatedDelay: Duration.zero);
  final AuthSession fresh;

  @override
  Future<AuthSession?> refreshSession(String? failedAccessToken) async => fresh;
}

class _RecordingAlerts extends FamilyAlertController {
  _RecordingAlerts() : super(AlertRepo());
  final sessions = <String?>[];

  @override
  void setSession(String? session, {required bool ready}) {
    sessions.add(session);
    super.setSession(session, ready: ready);
  }
}

class _CountingTokens extends DeviceTokenCoordinator {
  _CountingTokens()
      : super(
            messaging: Messaging(),
            store: TokenStore(),
            clearHealth: () {},
            clearNotifications: () async {},
            clientForSession: (_) => throw UnimplementedError());
  int activations = 0;

  @override
  Future<void> activate(AuthSession session) async => activations++;
}
