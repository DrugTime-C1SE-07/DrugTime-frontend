import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/core/contracts/dose_outbox.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/notification/device_token_coordinator_test.dart'
    show tokenSession;
import '../adherence_history/adherence_history_test_helpers.dart';

/// adhoc-20261130-client-data-cache: "Thuốc của tôi" chỉ tải lại khi tồn kho có thể đã đổi.
void main() {
  late AuthController auth;
  late _CountingMedications medications;

  setUp(() {
    auth = AuthController(InMemoryAuthRepository(
        initialSession: tokenSession('one'), simulatedDelay: Duration.zero));
    medications = _CountingMedications();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DrugTimeApp(
      authController: auth,
      medicationRepository: medications,
      consentRepository: InMemoryConsentRepository(),
      adherenceHistoryRepository: FakeHistoryRepository(),
      scheduleSource: _MorningSchedule(),
      doseOutbox: _SyncedOutbox(),
      clock: () => DateTime.parse('2026-10-19T07:50:00+07:00'),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.byWidgetPredicate(
        (w) => w is NavigationDestination && w.label == label));
    await tester.pumpAndSettle();
  }

  Future<void> tearDownApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  }

  testWidgets('entering My Medications without a change makes no request',
      (tester) async {
    await pumpApp(tester);
    final before = medications.fetches;

    await openTab(tester, 'Thuốc');

    expect(medications.fetches, before);
    await tearDownApp(tester);
  });

  testWidgets('confirming a Home dose refreshes stock on My Medications (AC10)',
      (tester) async {
    await pumpApp(tester);
    final home = HomeScheduleScope.maybeOf(
        tester.element(find.byType(Navigator).first))!;
    expect(home.day, isNotNull, reason: 'Trang chủ phải có liều chờ');
    final dose = home.day!.doses
        .firstWhere((d) => d.status == HistoryDoseStatus.pending);
    final before = medications.fetches;

    await home.confirm(dose);
    await tester.pumpAndSettle();
    expect(medications.fetches, before, reason: 'chưa vào tab thì chưa tải');

    await openTab(tester, 'Thuốc');
    expect(medications.fetches, before + 1);

    await openTab(tester, 'Trang chủ');
    await openTab(tester, 'Thuốc');
    expect(medications.fetches, before + 1, reason: 'đã mới, không tải lại');
    await tearDownApp(tester);
  });

  testWidgets('returning to the app refreshes stock on next visit (AC11)',
      (tester) async {
    await pumpApp(tester);
    final before = medications.fetches;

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
    await tester.pumpAndSettle();
    await openTab(tester, 'Thuốc');

    expect(medications.fetches, before + 1);
    await tearDownApp(tester);
  });

  testWidgets('returning to the app while on My Medications refreshes (AC11)',
      (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'Thuốc');
    final before = medications.fetches;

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
    await tester.pumpAndSettle();

    expect(medications.fetches, before + 1, reason: 'không cần rời tab');
    await tearDownApp(tester);
  });
}

class _CountingMedications extends InMemoryMedicationRepository {
  int fetches = 0;

  @override
  Future<List<Medication>> fetchAll() {
    fetches++;
    return super.fetchAll();
  }
}

/// Một liều 08:00 thứ Hai (2026-10-19) để Trang chủ có liều chờ xác nhận.
class _MorningSchedule implements ScheduleRemoteDataSource {
  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules(
          {required String patientId}) async =>
      [
        LocalMedicationSchedule(
          id: 1,
          patientUserId: patientId,
          userMedicationId: 1,
          medicationId: 1,
          medicationName: 'Thuốc thử nghiệm',
          quantityPerDose: '1',
          dosesPerDay: 1,
          intakeTime: '08:00:00',
          daysOfWeek: const [1],
          reminderEnabled: true,
          effectiveFrom: DateTime.utc(2026, 1, 1),
          serverSyncedAt: DateTime.utc(2026, 1, 1),
        ),
      ];
}

/// Ghi liều xong là coi như đã đồng bộ lên server.
class _SyncedOutbox implements DoseOutbox {
  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) async =>
      LocalDoseLog(
        clientUuid: 'uuid-$medicationScheduleId',
        medicationScheduleId: medicationScheduleId,
        scheduledAt: scheduledAt,
        takenAt: takenAt,
        status: DoseLogStatus.taken,
        syncState: DoseLogSyncState.synced,
        localUpdatedAt: takenAt,
      );

  @override
  Stream<DoseLogSyncState?> watchStatus(String clientUuid) =>
      Stream.value(DoseLogSyncState.synced);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
