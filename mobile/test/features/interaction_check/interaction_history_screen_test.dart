import 'package:drugtime_mobile/features/interaction_check/data/repositories/interaction_history_store.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/repositories/interaction_check_repository.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/screens/interaction_history_screen.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/state/interaction_history_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeInteractionRepo implements InteractionCheckRepository {
  InteractionCheckResult nextResult = const InteractionCheckResult(
    status: InteractionCheckStatus.noneFound,
    interactions: [],
  );
  int calls = 0;

  @override
  Future<InteractionCheckResult> checkPatientInteractions({
    required String patientId,
    int? candidateMedicationId,
    double? candidateDoseAmount,
    String? candidateDoseUnit,
    List<int>? medicationIds,
  }) async {
    calls++;
    return nextResult;
  }
}

void main() {
  testWidgets(
      'InteractionHistoryScreen shows empty state (S06e-empty) instead of sample data',
      (tester) async {
    final store = MemoryInteractionHistoryStore();
    final controller = InteractionHistoryController(store);
    await controller.setPatient('patient-1');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      InteractionHistoryScope(
        controller: controller,
        child: const MaterialApp(home: InteractionHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('interaction-history-empty-state')),
        findsOneWidget);
    expect(find.text('Chưa có lịch sử kiểm tra'), findsOneWidget);
    expect(find.text('Paracetamol ⇄ Warfarin'), findsNothing);
    expect(find.byKey(const Key('interaction-recheck-button')), findsOneWidget);
  });

  testWidgets(
      'InteractionHistoryScreen filters 3 statuses, persists userActions, and runs real recheck',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = MemoryInteractionHistoryStore();
    final historyController = InteractionHistoryController(
      store,
      clock: () => DateTime.utc(2026, 11, 20, 6, 0),
    );
    addTearDown(historyController.dispose);

    final interactionRepo = _FakeInteractionRepo();
    final medRepo = InMemoryMedicationRepository(seed: [
      const Medication(
        id: 'm1',
        catalogId: '101',
        name: 'Metformin 500mg',
        activeIngredient: 'Metformin',
        strength: '500mg',
        dosePerIntake: 1,
        unit: 'viên',
        frequency: DoseFrequency.once,
        times: [DoseTime(8, 0)],
        daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
        timing: IntakeTiming.afterMeal,
        status: MedicationStatus.active,
      ),
      const Medication(
        id: 'm2',
        catalogId: '102',
        name: 'Losartan 50mg',
        activeIngredient: 'Losartan',
        strength: '50mg',
        dosePerIntake: 1,
        unit: 'viên',
        frequency: DoseFrequency.once,
        times: [DoseTime(20, 0)],
        daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
        timing: IntakeTiming.afterMeal,
        status: MedicationStatus.active,
      ),
    ]);
    final medController = MedicationController(
      medRepo,
      interactionCheckRepository: interactionRepo,
    );
    await medController.load();
    addTearDown(medController.dispose);

    await historyController.setPatient('patient-1');
    // Seed 3 records covering all 3 QD-37 statuses.
    await historyController.recordCheck(
      patientId: 'patient-1',
      checkedAt: DateTime.utc(2026, 11, 10, 3, 0),
      medicationNames: const ['Metformin 500mg', 'Cimetidine 400mg'],
      result: const InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [
          InteractionFinding(
            ingredientAId: 1,
            ingredientAName: 'Metformin',
            ingredientBId: 2,
            ingredientBName: 'Cimetidine',
            medicationAName: 'Metformin 500mg',
            medicationBName: 'Cimetidine 400mg',
            severityLevel: 3,
            interactionType: 'drug_drug',
            handlingType: 'can_than_trong',
            description: 'Tăng nồng độ Metformin.',
            warningMessage: 'Cần theo dõi đường huyết.',
            source: 'Dược thư',
          ),
        ],
      ),
    );
    await historyController.recordCheck(
      patientId: 'patient-1',
      checkedAt: DateTime.utc(2026, 11, 12, 3, 0),
      medicationNames: const ['Thuốc Đông y X', 'Metformin 500mg'],
      result: const InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: [],
        insufficientDataMedications: [
          InsufficientDataMedication(
            medicationId: 99,
            medicationName: 'Thuốc Đông y X',
            reason: 'Chưa có dữ liệu hoạt chất',
          ),
        ],
      ),
    );
    await historyController.recordCheck(
      patientId: 'patient-1',
      checkedAt: DateTime.utc(2026, 11, 15, 3, 0),
      medicationNames: const ['Metformin 500mg', 'Losartan 50mg'],
      result: const InteractionCheckResult(
        status: InteractionCheckStatus.noneFound,
        interactions: [],
      ),
    );

    await tester.pumpWidget(
      MedicationScope(
        controller: medController,
        child: InteractionHistoryScope(
          controller: historyController,
          child: const MaterialApp(home: InteractionHistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Summary & filter chips: insufficientData is NOT counted as An toàn (QD-37).
    expect(find.widgetWithText(ChoiceChip, 'Tất cả (3)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Cần theo dõi (2)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'An toàn (1)'), findsOneWidget);
    expect(find.text('Chưa đủ dữ liệu'), findsOneWidget);
    expect(find.text('Metformin ⇄ Cimetidine'), findsOneWidget);

    // Filter by "An toàn": insufficientData must NOT appear under "An toàn".
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'An toàn (1)'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'An toàn (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Không phát hiện tương tác nguy cơ'), findsOneWidget);
    expect(find.text('Chưa đủ dữ liệu'), findsNothing);
    expect(find.text('Metformin ⇄ Cimetidine'), findsNothing);

    // Filter back to "Tất cả" and open finding detail sheet.
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Tất cả (3)'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tất cả (3)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metformin ⇄ Cimetidine'));
    await tester.pumpAndSettle();

    expect(find.text('Chi tiết lần kiểm tra'), findsOneWidget);
    expect(find.text('Mức độ 3'), findsOneWidget);
    expect(find.textContaining('Cần theo dõi đường huyết'), findsOneWidget);

    // Select user action chip and verify it persists in store.
    await tester.tap(find.text('Đã hỏi ý kiến bác sĩ'));
    await tester.pumpAndSettle();
    final updatedItem = historyController.items
        .firstWhere((e) => e.status == InteractionCheckStatus.found);
    expect(updatedItem.userActions, ['Đã hỏi ý kiến bác sĩ']);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Tap real "Kiểm tra lại ngay" CTA -> invokes MedicationController.checkInteractions.
    interactionRepo.nextResult = const InteractionCheckResult(
      status: InteractionCheckStatus.noneFound,
      interactions: [],
    );
    await tester.tap(find.byKey(const Key('interaction-recheck-button')));
    await tester.pumpAndSettle();

    expect(interactionRepo.calls, 1);
    expect(historyController.items, hasLength(4));
    expect(find.widgetWithText(ChoiceChip, 'Tất cả (4)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'An toàn (2)'), findsOneWidget);
  });
}
