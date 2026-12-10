import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/profile_failure.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import '../../core/notification/device_token_coordinator_test.dart'
    show tokenSession;

void main() {
  testWidgets('simple profile keeps its text readable at 200 percent',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = ProfileController(null)
      ..error = const ProfileFailure(ProfileFailureKind.network);
    addTearDown(profile.dispose);
    await tester.pumpWidget(ProfileScope(
      controller: profile,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(
            body: ProfileScreen(active: false, simpleMode: true)),
      ),
    ));
    for (final label in ['Hồ sơ', 'Tải lại hồ sơ']) {
      expect(tester.widget<Text>(find.text(label)).style!.fontSize,
          greaterThanOrEqualTo(18));
    }
    await tester.scrollUntilVisible(
        find.text('Họ tên, ngày sinh, giới tính'), 180);
    expect(
        tester
            .widget<Text>(find.text('Họ tên, ngày sinh, giới tính'))
            .style!
            .fontSize,
        greaterThanOrEqualTo(18));
    await tester.tap(find.byTooltip('Cài đặt hồ sơ'));
    await tester.pumpAndSettle();
    for (final label in ['Cài đặt', 'Đăng xuất']) {
      expect(tester.widget<Text>(find.text(label)).style!.fontSize,
          greaterThanOrEqualTo(18));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'logout waits, reports cleanup failure and permits retry with old session',
      (tester) async {
    final auth = AuthController(InMemoryAuthRepository(
        initialSession: tokenSession('A'), simulatedDelay: Duration.zero));
    await auth.initSession();
    final pending = Completer<void>();
    auth.beforeSignOut = (_) => pending.future;
    final profile = ProfileController(null);
    await tester.pumpWidget(AuthScope(
        controller: auth,
        child: ProfileScope(
            controller: profile,
            child: const MaterialApp(
                home: Scaffold(body: ProfileScreen(active: false))))));
    await tester.tap(find.byTooltip('Cài đặt hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng xuất'));
    await tester.pump();
    expect(auth.isAuthenticated, true);
    expect(auth.isSigningOut, true);
    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, true);
    expect(find.textContaining('Chưa hoàn tất đăng xuất'), findsOneWidget);
    auth.beforeSignOut = (_) async {};
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, false);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    profile.dispose();
  });
}
