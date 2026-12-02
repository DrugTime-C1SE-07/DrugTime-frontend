import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/screens/dose_detail_screen.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/widgets/dose_history_tile.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/widgets/dose_timeline_rail.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/widgets/history_motion.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'adherence_history_test_helpers.dart';

void main() {
  testWidgets(
      'DoseDetailScreen displays real medication details, recent history and handles real confirm',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var confirmCalls = 0;
    var shouldSucceed = false;
    final scheduledAt = DateTime.utc(2026, 11, 20, 13, 0); // 20:00 VN
    final asOf = DateTime.utc(2026, 11, 20, 13, 10); // 20:10 VN (in window)
    final dose = HistoryDose(
      medicationId: 1,
      scheduleId: 1,
      medicationName: 'Losartan 50 mg',
      scheduledAt: scheduledAt,
      takenAt: null,
      status: HistoryDoseStatus.pending,
      statusSource: 'local',
    );
    const medication = Medication(
      id: '1',
      catalogId: '10',
      name: 'Losartan 50 mg',
      activeIngredient: 'Losartan',
      strength: '50 mg',
      unit: 'viên',
      dosePerIntake: 2,
      frequency: DoseFrequency.once,
      timing: IntakeTiming.afterMeal,
    );
    final schedule = LocalMedicationSchedule(
      id: 1,
      patientUserId: 'patient-1',
      userMedicationId: 1,
      medicationId: 10,
      medicationName: 'Losartan 50 mg',
      strengthText: '50 mg',
      dosageForm: 'Viên nén',
      quantityPerDose: '2',
      dosesPerDay: 1,
      intakeTime: '20:00:00',
      daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
      reminderEnabled: true,
      effectiveFrom: DateTime.utc(2026, 11, 1),
      serverSyncedAt: DateTime.utc(2026, 11, 20),
    );
    final recentDoses = [
      HistoryDose(
        medicationId: 1,
        scheduleId: 1,
        medicationName: 'Losartan 50 mg',
        scheduledAt: scheduledAt.subtract(const Duration(days: 1)),
        takenAt: scheduledAt.subtract(const Duration(days: 1))
            .add(const Duration(minutes: 5)),
        status: HistoryDoseStatus.taken,
        statusSource: 'server',
      ),
      HistoryDose(
        medicationId: 1,
        scheduleId: 1,
        medicationName: 'Losartan 50 mg',
        scheduledAt: scheduledAt.subtract(const Duration(days: 2)),
        takenAt: null,
        status: HistoryDoseStatus.missed,
        statusSource: 'server',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: DoseDetailScreen(
          dose: dose,
          asOf: asOf,
          schedule: schedule,
          medication: medication,
          recentDoses: recentDoses,
          note: 'Uống với nhiều nước',
          canConfirm: true,
          onConfirm: () async {
            confirmCalls++;
            return shouldSucceed;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chi tiết liều dùng'), findsOneWidget);
    expect(find.text('Losartan 50 mg'), findsOneWidget);
    expect(find.text('2 viên · Sau ăn'), findsOneWidget);
    expect(find.text('1 viên · Trước ăn tối'), findsNothing);
    expect(find.text('Trước ăn tối'), findsNothing);
    expect(find.text('Sau ăn'), findsOneWidget);
    expect(find.text('50 mg'), findsOneWidget);
    expect(find.text('Uống với nhiều nước'), findsOneWidget);
    expect(find.text('Hôm qua · 20:00'), findsOneWidget);
    expect(find.text('Đã uống lúc 20:05'), findsOneWidget);
    expect(find.text('18/11 · 20:00'), findsOneWidget);
    expect(find.text('Bỏ lỡ liều'), findsOneWidget);

    // Failed confirm keeps button enabled and shows failure message.
    await tester.tap(find.byKey(const Key('dose-confirm-button')));
    await tester.pumpAndSettle();
    expect(confirmCalls, 1);
    expect(find.text('Chưa ghi nhận được liều. Vui lòng thử lại.'),
        findsOneWidget);
    expect(find.text('✓ Xác nhận đã uống'), findsOneWidget);

    // Retry succeeds and updates state to confirmed.
    shouldSucceed = true;
    await tester.tap(find.byKey(const Key('dose-confirm-button')));
    await tester.pumpAndSettle();
    expect(confirmCalls, 2);
    expect(find.text('Đã xác nhận uống'), findsOneWidget);
    expect(find.textContaining('Đã xác nhận uống liều Losartan 50 mg'),
        findsOneWidget);
  });

  testWidgets(
      'DoseDetailScreen shows honest fallbacks when metadata/history empty and hides CTA when canConfirm is false',
      (tester) async {
    final scheduledAt = DateTime.utc(2026, 11, 20, 13, 0); // 20:00 VN
    final dose = HistoryDose(
      medicationId: 2,
      scheduleId: 2,
      medicationName: 'Metformin 500mg',
      scheduledAt: scheduledAt,
      takenAt: null,
      status: HistoryDoseStatus.pending,
      statusSource: 'local',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DoseDetailScreen(
          dose: dose,
          asOf: scheduledAt.subtract(const Duration(hours: 3)),
          canConfirm: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Theo lịch nhắc'), findsOneWidget);
    expect(find.text('Theo chỉ định'), findsOneWidget);
    expect(find.text('1 viên · Trước ăn tối'), findsNothing);
    expect(find.byKey(const Key('dose-recent-history-empty')), findsOneWidget);
    expect(find.text('Chưa có lịch sử gần đây'), findsOneWidget);
    expect(find.byKey(const Key('dose-confirm-button')), findsNothing);
  });

  testWidgets('tile flies into the detail card with a shared Hero tag (AC12)',
      (tester) async {
    await pumpHistory(tester, FakeHistoryRepository());
    final c = AdherenceHistoryScope.read(
        tester.element(find.byKey(const Key('history-title'))));
    await c.selectDay(DateTime.utc(2026, 10, 19));
    await tester.pumpAndSettle();
    final tile = find.byType(DoseHistoryTile).first;
    final dose = tester.widget<DoseHistoryTile>(tile).dose;
    final tag = DoseHeroTag(dose.scheduleId, dose.scheduledAt);
    final tileRect = tester.getRect(tile);

    await tester.tap(tile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final flying = find.byWidgetPredicate((w) => w is Hero && w.tag == tag,
        skipOffstage: false);
    expect(flying, findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết liều dùng'), findsOneWidget);
    final detailHero = tester.widget<Hero>(find.byType(Hero).last);
    expect(detailHero.tag, tag);
    final route = ModalRoute.of(tester.element(find.byType(DoseDetailScreen)))!;
    expect(route, isA<HistoryPageRoute<void>>());
    expect((route as PageRoute).allowSnapshotting, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết liều dùng'), findsNothing);
    expect(tester.getRect(find.byType(DoseHistoryTile).first), tileRect);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion opens the detail without a hero flight (AC12)',
      (tester) async {
    final c =
        await pumpHistory(tester, FakeHistoryRepository(), reducedMotion: true);
    await c.selectDay(DateTime.utc(2026, 10, 19));
    await tester.pump();
    await tester.tap(find.byType(DoseHistoryTile).first);
    await tester.pump();
    await tester.pump();
    expect(find.text('Chi tiết liều dùng'), findsOneWidget);
    expect(
        tester
            .widgetList<HeroMode>(find.byType(HeroMode, skipOffstage: false))
            .every((m) => !m.enabled),
        isTrue);
    expect(tester.takeException(), isNull);
  });
}
