import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/consent/domain/entities/consent.dart';
import 'package:drugtime_mobile/features/consent/domain/entities/consent_failure.dart';
import 'package:drugtime_mobile/features/consent/presentation/state/consent_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/notification/device_token_coordinator_test.dart'
    show tokenSession;
import '../features/adherence_history/adherence_history_test_helpers.dart';
import '../features/profile/profile_test_helpers.dart';

/// Server consent: lỗi mạng tới khi [online] bật.
class _FlakyConsents extends InMemoryConsentRepository {
  _FlakyConsents({super.granted});

  bool online = false;
  int reads = 0;

  @override
  Future<List<ConsentState>> fetchAll() {
    reads++;
    if (!online) throw const ConsentFailure(ConsentFailureKind.network);
    return super.fetchAll();
  }
}

class _Schedules implements ScheduleRemoteDataSource {
  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules(
          {required String patientId}) async =>
      const [];
}

/// adhoc-20261203-reminder-lockscreen-home AC3: consent tải lỗi một lần không được
/// khóa Trang chủ tới khi tắt app.
void backgroundThenResume(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  late AuthController auth;
  late FakeHistoryRepository history;

  setUp(() {
    auth = AuthController(InMemoryAuthRepository(
        initialSession: tokenSession('one'), simulatedDelay: Duration.zero));
    history = FakeHistoryRepository()
      ..failure = const ConsentFailure(ConsentFailureKind.network);
  });
  tearDown(() => auth.dispose());

  Future<HomeScheduleController> openHome(
      WidgetTester tester, _FlakyConsents consents) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DrugTimeApp(
      authController: auth,
      profileRepository: FakeProfileRepository(),
      adherenceHistoryRepository: history,
      medicationRepository: InMemoryMedicationRepository(),
      consentRepository: consents,
      scheduleSource: _Schedules(),
      clock: () => historyNow,
    ));
    await tester.pumpAndSettle();
    return HomeScheduleScope.maybeOf(
        tester.element(find.byType(Navigator).first))!;
  }

  testWidgets('consent failed at launch, pull to refresh loads today (AC3a)',
      (tester) async {
    final consents = _FlakyConsents();
    final home = await openHome(tester, consents);
    expect(home.failed, isTrue);

    consents.online = true;
    history.failure = null;
    await tester.fling(
        find.byKey(const Key('home-dose-list')), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(home.failed, isFalse);
    expect(history.calls, isNotEmpty);
    expect(
        ConsentScope.read(tester.element(find.byType(Navigator).first))
            .isLoaded,
        isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'consent failed at launch, resume reloads consent and today (AC3b)',
      (tester) async {
    final consents = _FlakyConsents();
    final home = await openHome(tester, consents);
    expect(home.failed, isTrue);
    final reads = consents.reads;

    consents.online = true;
    history.failure = null;
    backgroundThenResume(tester);
    await tester.pumpAndSettle();

    expect(consents.reads, greaterThan(reads));
    expect(home.failed, isFalse);
    expect(history.calls, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('consent loaded without health_data never reads history (AC3c)',
      (tester) async {
    final consents = _FlakyConsents(granted: const {ConsentPurpose.terms})
      ..online = true;
    history.failure = null;
    await openHome(tester, consents);
    final context = tester.element(find.byType(Navigator).first);
    expect(ConsentScope.read(context).hasHealthData, isFalse);
    // Màn đồng ý chặn trước Trang chủ; kéo lại hay quay lại app cũng không đọc lịch sử.
    backgroundThenResume(tester);
    await tester.pumpAndSettle();
    expect(history.calls, isEmpty);
    expect(HomeScheduleScope.maybeOf(context)!.day, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
