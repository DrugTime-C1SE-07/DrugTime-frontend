import 'dart:async';

import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/home_screen.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/living_banner.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/pet_props_painter.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/health_profile.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/profile_failure.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../profile/profile_test_helpers.dart';

void main() {
  testWidgets('profile completion opens welcome once over the empty home',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = AuthController(
      InMemoryAuthRepository(
        simulatedDelay: Duration.zero,
        initialSession: AuthSession(
          userId: 'u-1',
          accessToken: 'test-token',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
          profileComplete: true,
        ),
      ),
    );

    await tester.pumpWidget(
      DrugTimeApp(
        authController: auth,
        profileRepository: FakeProfileRepository(),
        medicationRepository: InMemoryMedicationRepository(seed: []),
      ),
    );

    await tester.pumpAndSettle();

    final welcome = find.text('Chào mừng đến với DrugTime!');
    expect(welcome, findsNothing);

    final navbar = find.byType(NavigationBar);
    Navigator.of(tester.element(navbar)).pushReplacementNamed(
      AppRoutes.home,
      arguments: HomeEntry.profileCompleted,
    );

    await tester.pumpAndSettle();
    expect(welcome, findsOneWidget);

    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();

    expect(welcome, findsNothing);
    expect(find.text('Chưa có lịch uống thuốc'), findsOneWidget);
    // trang chủ chưa có thuốc cũng có banner sống (AC15)
    expect(find.byType(LivingBanner), findsOneWidget);
    expect(tester.widget<NavigationBar>(navbar).selectedIndex, 0);

    for (final [index, label] in [
      [1, 'Thuốc'],
      [2, 'Lịch nhắc'],
      [3, 'Hồ sơ'],
      [0, 'Trang chủ'],
    ]) {
      await tester.tap(find.byTooltip(label as String));
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(navbar).selectedIndex, index);
    }

    expect(welcome, findsNothing);
  });

  Future<void> showHome(
    WidgetTester tester,
    ProfileController controller, {
    HomeScheduleController? schedule,
  }) async {
    final home = HomeScreen(
      active: true,
      onFamily: () {},
      onSchedule: () {},
    );

    await tester.pumpWidget(
      ProfileScope(
        controller: controller,
        child: MaterialApp(
          home: Scaffold(
            body: schedule == null
                ? home
                : HomeScheduleScope(
                    controller: schedule,
                    child: home,
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('banner updates through all four greetings in Vietnam',
      (tester) async {
    var now = DateTime.utc(2026, 11, 16, 3);
    final schedule = HomeScheduleController(
      null,
      null,
      (_, __) async => HomeConfirmation.failed,
      clock: () => now,
    );
    final profile = ProfileController(FakeProfileRepository());

    addTearDown(schedule.dispose);
    addTearDown(profile.dispose);

    await showHome(tester, profile, schedule: schedule);
    expect(find.textContaining('Chào buổi sáng'), findsOneWidget);

    now = DateTime.utc(2026, 11, 16, 3, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('Chào buổi trưa'), findsOneWidget);

    now = DateTime.utc(2026, 11, 16, 5, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('Chào buổi chiều'), findsOneWidget);

    now = DateTime.utc(2026, 11, 16, 11);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('Chào buổi chiều'), findsOneWidget);

    now = DateTime.utc(2026, 11, 16, 11, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('Chào buổi tối'), findsOneWidget);
  });

  testWidgets('skeleton transitions to real name and empty schedule',
      (tester) async {
    final repo = FakeProfileRepository()
      ..pendingRead = Completer<HealthProfile>();
    final controller = ProfileController(repo);
    addTearDown(controller.dispose);

    await showHome(tester, controller);

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Đang tải trang chủ',
      ),
      findsOneWidget,
    );

    repo.pendingRead!.complete(const HealthProfile(fullName: 'Tên thật'));
    await tester.pumpAndSettle();

    expect(find.textContaining(', thật'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Đang tải trang chủ',
      ),
      findsNothing,
    );

    expect(find.text('Losartan'), findsNothing);
    expect(find.text('1/4 liều'), findsNothing);
    expect(find.byType(Image), findsWidgets);

    final orange = find.byWidgetPredicate(
      (widget) =>
          widget is ColoredBox && widget.color == const Color(0xFFFFAC56),
    );
    expect(orange, findsOneWidget);
    expect(tester.getSize(orange).height, greaterThan(0));
  });

  testWidgets('network error ends loading and retry loads name',
      (tester) async {
    final repo = FakeProfileRepository()
      ..fetchFailure = const ProfileFailure(ProfileFailureKind.network);
    final controller = ProfileController(repo);
    addTearDown(controller.dispose);

    await showHome(tester, controller);
    await tester.pumpAndSettle();

    expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Đang tải trang chủ',
      ),
      findsNothing,
    );

    repo.fetchFailure = null;
    await tester.tap(find.text('Tải lại hồ sơ'));
    await tester.pumpAndSettle();

    expect(find.textContaining(', Mai'), findsOneWidget);
  });

  testWidgets('revocation and account switch reject old results',
      (tester) async {
    final repo = FakeProfileRepository()
      ..pendingRead = Completer<HealthProfile>();
    final controller = ProfileController(repo);
    addTearDown(controller.dispose);

    await showHome(tester, controller);

    controller.revoke();
    repo.pendingRead!.complete(const HealthProfile(fullName: 'Tên cũ'));
    await tester.pumpAndSettle();

    expect(find.text('Tên cũ'), findsNothing);
    expect(controller.profile, isNull);
    expect(
      find.text('Cần đồng ý xử lý dữ liệu sức khỏe để tiếp tục.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'trang chủ có thuốc: banner sống, pet chỉ hiện khi tải xong (AC14, AC15)',
      (tester) async {
    final repo = FakeProfileRepository()
      ..pendingRead = Completer<HealthProfile>();
    final controller = ProfileController(repo);
    addTearDown(controller.dispose);
    final schedule = HomeScheduleController(
        null, null, (_, __) async => HomeConfirmation.failed,
        clock: () => DateTime.utc(2026, 11, 16, 3));
    addTearDown(schedule.dispose);

    await showHome(tester, controller, schedule: schedule);
    expect(find.byType(LivingBanner), findsOneWidget);
    bool pet() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .any((c) => c.painter is PetScenePainter);
    expect(pet(), isFalse);

    repo.pendingRead!.complete(const HealthProfile(fullName: 'Tên thật'));
    await tester.pumpAndSettle();
    expect(find.textContaining(', thật'), findsOneWidget);
    expect(pet(), isTrue);
    // lịch lỗi: banner vẫn dựng, không có chip số liều
    expect(find.textContaining('liều'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'banner, lối tắt và tiêu đề đứng yên; chỉ danh sách cuộn, chip không bị cắt (AC6, N9)',
      (tester) async {
    final controller = ProfileController(FakeProfileRepository());
    addTearDown(controller.dispose);
    final schedule = HomeScheduleController(
        null, null, (_, __) async => HomeConfirmation.failed,
        clock: () => DateTime.utc(2026, 11, 16, 3));
    addTearDown(schedule.dispose);
    await showHome(tester, controller, schedule: schedule);
    await tester.pumpAndSettle();
    expect(find.byType(SliverPersistentHeader), findsNothing);
    final banner = tester.getRect(find.byType(LivingBanner));
    expect(
        banner.height,
        HomeLayout.bannerHeightFor(tester.view.physicalSize.height /
                tester.view.devicePixelRatio) +
            tester.view.padding.top / tester.view.devicePixelRatio);
    final header = tester.getRect(find.byKey(const Key('home-today-header')));
    final shortcut = tester.getRect(find.text('Dumi AI'));
    await tester.drag(
        find.byKey(const Key('home-dose-list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(LivingBanner)), banner);
    expect(tester.getRect(find.byKey(const Key('home-today-header'))), header);
    expect(tester.getRect(find.text('Dumi AI')), shortcut);
    expect(tester.takeException(), isNull);
  });

  group('adhoc-20261130-client-data-cache', () {
    Finder skeleton() => find.byWidgetPredicate((widget) =>
        widget is Semantics && widget.properties.label == 'Đang tải trang chủ');

    Future<ValueNotifier<bool>> showSwitchable(
        WidgetTester tester, ProfileController controller) async {
      final active = ValueNotifier(true);
      addTearDown(active.dispose);
      await tester.pumpWidget(ProfileScope(
        controller: controller,
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: active,
              builder: (_, on, __) =>
                  HomeScreen(active: on, onFamily: () {}, onSchedule: () {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return active;
    }

    testWidgets('first visit shows skeleton (AC4)', (tester) async {
      final repo = FakeProfileRepository()
        ..pendingRead = Completer<HealthProfile>();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      await showHome(tester, controller);
      expect(skeleton(), findsOneWidget);
      repo.pendingRead!.complete(repo.value);
      await tester.pumpAndSettle();
    });

    testWidgets(
        'returning to Home keeps name, no skeleton, refetches once (AC1)',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final active = await showSwitchable(tester, controller);
      expect(find.textContaining(', Mai'), findsOneWidget);
      final reads = repo.reads;

      active.value = false;
      await tester.pump();
      repo.pendingRead = Completer<HealthProfile>();
      active.value = true;
      await tester.pump();
      await tester.pump();

      expect(controller.loading, isTrue);
      expect(skeleton(), findsNothing);
      expect(find.textContaining(', Mai'), findsOneWidget);
      expect(repo.reads, reads + 1);
      repo.pendingRead!.complete(const HealthProfile(fullName: 'Lan Mới'));
      await tester.pumpAndSettle();
      expect(find.textContaining(', Mới'), findsOneWidget);
    });

    testWidgets('failed refresh keeps name and shows stale notice (AC12)',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final active = await showSwitchable(tester, controller);

      active.value = false;
      await tester.pump();
      repo.fetchFailure = const ProfileFailure(ProfileFailureKind.network);
      active.value = true;
      await tester.pumpAndSettle();

      expect(find.textContaining(', Mai'), findsOneWidget);
      expect(find.byKey(const Key('stale-data-notice')), findsOneWidget);
      expect(find.text('Tải lại hồ sơ'), findsNothing);
    });

    testWidgets('offline retry never hides the stale notice (AC2)',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final active = await showSwitchable(tester, controller);
      active.value = false;
      await tester.pump();
      repo.fetchFailure = const ProfileFailure(ProfileFailureKind.network);
      active.value = true;
      await tester.pumpAndSettle();
      final notice = find.byKey(const Key('stale-data-notice'));
      expect(notice, findsOneWidget);

      repo.fetchFailure = null;
      repo.pendingRead = Completer<HealthProfile>();
      await tester.tap(notice);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(notice, findsOneWidget, reason: 'khung hình $i');
        expect(skeleton(), findsNothing);
      }
      repo.pendingRead!
          .completeError(const ProfileFailure(ProfileFailureKind.network));
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
    });

    testWidgets('retry after a first failed load shows no skeleton (AC2)',
        (tester) async {
      final repo = FakeProfileRepository()
        ..fetchFailure = const ProfileFailure(ProfileFailureKind.network);
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      await showSwitchable(tester, controller);
      expect(skeleton(), findsNothing);

      repo.fetchFailure = null;
      repo.pendingRead = Completer<HealthProfile>();
      unawaited(controller.load());
      await tester.pump();
      expect(skeleton(), findsNothing);
      repo.pendingRead!.complete(repo.value);
      await tester.pumpAndSettle();
      expect(find.textContaining(', Mai'), findsOneWidget);
    });
  });

  group('Home pull to refresh', () {
    final list = find.byKey(const Key('home-dose-list'));

    /// Shell giả: nghe vuốt ngang như SharedAxisTabSwitcher.
    Future<List<int>> showInShell(
        WidgetTester tester, ProfileController controller) async {
      // Màn cao: lịch ngắn hơn khung, danh sách không tự cuộn được.
      tester.view.physicalSize = const Size(375, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final swipes = <int>[];
      await tester.pumpWidget(ProfileScope(
        controller: controller,
        child: MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              onHorizontalDragStart: (_) => swipes.add(1),
              child:
                  HomeScreen(active: true, onFamily: () {}, onSchedule: () {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return swipes;
    }

    testWidgets('pulling down a short list reloads the profile',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final swipes = await showInShell(tester, controller);
      final reads = repo.reads;

      await tester.drag(list, const Offset(0, 700));
      await tester.pumpAndSettle();

      expect(repo.reads, reads + 1);
      expect(swipes, isEmpty);
    });

    // Chặn hồi quy: test này cũng pass trên code trước khi sửa (chưa tái hiện được
    // vuốt chéo bị bắt thành chuyển tab trong widget test); kiểm thật trên máy.
    testWidgets('slightly diagonal downward swipe does not switch tab',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final swipes = await showInShell(tester, controller);

      await tester.drag(list, const Offset(60, 700));
      await tester.pumpAndSettle();

      expect(swipes, isEmpty);
    });

    testWidgets('horizontal swipe on the list still reaches the tab switcher',
        (tester) async {
      final repo = FakeProfileRepository();
      final controller = ProfileController(repo);
      addTearDown(controller.dispose);
      final swipes = await showInShell(tester, controller);
      final reads = repo.reads;

      await tester.drag(list, const Offset(-300, 10));
      await tester.pumpAndSettle();

      expect(swipes, hasLength(1));
      expect(repo.reads, reads);
    });
  });
}
