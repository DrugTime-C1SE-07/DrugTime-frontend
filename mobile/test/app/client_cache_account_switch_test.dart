import 'dart:async';

import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/features/profile/data/repositories/cached_health_setup_repository.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/health_setup.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/notification/device_token_coordinator_test.dart'
    show tokenSession;
import '../features/adherence_history/adherence_history_test_helpers.dart';
import '../features/profile/profile_test_helpers.dart';

/// adhoc-20261130-client-data-cache AC7: đổi tài khoản X → Y không lộ dữ liệu của X
/// ở Trang chủ, Lịch nhắc, Hồ sơ, Thuốc của tôi trong lúc Y đang tải.
void main() {
  testWidgets('switching account shows none of the previous account data',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = AuthController(InMemoryAuthRepository(
        initialSession: tokenSession('one'), simulatedDelay: Duration.zero));
    final profiles = FakeProfileRepository();
    final history = FakeHistoryRepository();
    final medications = _GatedMedications();
    final catalogSource = _CountingCatalog();
    final catalog = CachedHealthSetupRepository(catalogSource);

    await tester.pumpWidget(DrugTimeApp(
      authController: auth,
      profileRepository: profiles,
      adherenceHistoryRepository: history,
      medicationRepository: medications,
      healthSetupRepository: catalog,
      consentRepository: InMemoryConsentRepository(),
      clock: () => historyNow,
    ));
    await tester.pumpAndSettle();
    for (final tab in ['Thuốc', 'Lịch nhắc', 'Hồ sơ', 'Trang chủ']) {
      await tester.tap(find.byWidgetPredicate(
          (w) => w is NavigationDestination && w.label == tab));
      await tester.pumpAndSettle();
    }
    final context = tester.element(find.byType(Navigator).first);
    final profile = ProfileScope.read(context);
    final reminders = AdherenceHistoryScope.read(context);
    final meds = MedicationScope.read(context);
    final home = HomeScheduleScope.maybeOf(context)!;
    expect(profile.profile?.fullName, 'Nguyễn Mai');
    expect(reminders.history, isNotNull);
    expect(meds.medications, isNotEmpty);
    final xMedication = meds.medications.first.name;
    await catalog.allergens();
    final catalogReads = catalogSource.reads;

    // Y chưa tải xong: mọi nguồn dữ liệu bị giữ lại.
    profiles.pendingRead = Completer();
    history.delayed = true;
    medications.gate = Completer();
    await auth.signOut();
    await tester.pump();
    await auth.requestOtp('0912345678');
    await auth.verifyOtp(token: '123456');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(auth.currentSession?.userId, isNot('one'));
    expect(profile.profile, isNull);
    expect(reminders.history, isNull);
    expect(meds.medications, isEmpty);
    expect(home.day, isNull);
    expect(find.text('Nguyễn Mai', skipOffstage: false), findsNothing);
    expect(find.text(xMedication, skipOffstage: false), findsNothing);
    expect(find.text('Metformin 500 mg', skipOffstage: false), findsNothing);
    await catalog.allergens();
    expect(catalogSource.reads, catalogReads + 1,
        reason: 'danh mục của phiên trước đã bị xoá');

    medications.gate!.complete();
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
}

class _GatedMedications extends InMemoryMedicationRepository {
  Completer<void>? gate;

  @override
  Future<List<Medication>> fetchAll() async {
    await gate?.future;
    return super.fetchAll();
  }
}

class _CountingCatalog extends FakeHealthSetupRepository {
  int reads = 0;

  @override
  Future<List<HealthSetupOption<String>>> allergens() {
    reads++;
    return super.allergens();
  }
}
