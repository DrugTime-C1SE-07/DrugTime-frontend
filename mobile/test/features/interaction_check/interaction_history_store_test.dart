import 'package:drugtime_mobile/features/interaction_check/data/repositories/interaction_history_store.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_history_entry.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/repositories/interaction_check_repository.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/state/interaction_history_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeInteractionRepo implements InteractionCheckRepository {
  InteractionCheckResult nextResult = const InteractionCheckResult(
    status: InteractionCheckStatus.noneFound,
    interactions: [],
  );
  int calls = 0;
  List<int>? lastMedicationIds;

  @override
  Future<InteractionCheckResult> checkPatientInteractions({
    required String patientId,
    int? candidateMedicationId,
    double? candidateDoseAmount,
    String? candidateDoseUnit,
    List<int>? medicationIds,
  }) async {
    calls++;
    lastMedicationIds = medicationIds;
    return nextResult;
  }
}

void main() {
  group('SharedPreferencesInteractionHistoryStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists all 3 statuses and isolates by patientId', () async {
      final store = SharedPreferencesInteractionHistoryStore();
      final itemFound = InteractionHistoryItem(
        id: 'h-1',
        checkedAt: DateTime.utc(2026, 12, 1, 8, 0),
        medicationCount: 2,
        status: InteractionCheckStatus.found,
        findings: const [
          InteractionFinding(
            ingredientAId: 1,
            ingredientAName: 'Warfarin',
            ingredientBId: 2,
            ingredientBName: 'Aspirin',
            medicationAName: 'Warfarin 5mg',
            medicationBName: 'Aspirin 81mg',
            severityLevel: 4,
            interactionType: 'drug_drug',
            handlingType: 'chong_chi_dinh',
            description: 'Tăng nguy cơ xuất huyết.',
            warningMessage: 'Chống chỉ định phối hợp.',
            source: 'Dược thư',
          ),
        ],
        allMedicationNames: const ['Warfarin 5mg', 'Aspirin 81mg'],
        userActions: const ['Đã hỏi ý kiến bác sĩ'],
      );
      final itemInsufficient = InteractionHistoryItem(
        id: 'h-2',
        checkedAt: DateTime.utc(2026, 12, 1, 9, 0),
        medicationCount: 2,
        status: InteractionCheckStatus.insufficientData,
        findings: const [],
        insufficientDataMedications: const [
          InsufficientDataMedication(
            medicationId: 99,
            medicationName: 'Thuốc A',
            reason: 'Chưa có ánh xạ hoạt chất',
          ),
        ],
        allMedicationNames: const ['Thuốc A', 'Paracetamol 500mg'],
      );
      final itemSafe = InteractionHistoryItem(
        id: 'h-3',
        checkedAt: DateTime.utc(2026, 12, 1, 10, 0),
        medicationCount: 2,
        status: InteractionCheckStatus.noneFound,
        findings: const [],
        allMedicationNames: const ['Vitamin D3', 'Metformin 500mg'],
      );

      await store.write('patient-a', [itemFound, itemInsufficient]);
      await store.write('patient-b', [itemSafe]);

      final loadedA = await store.read('patient-a');
      final loadedB = await store.read('patient-b');

      expect(loadedA, hasLength(2));
      expect(loadedA[0].status, InteractionCheckStatus.found);
      expect(loadedA[0].findings.single.severityLevel, 4);
      expect(loadedA[0].userActions, ['Đã hỏi ý kiến bác sĩ']);
      expect(loadedA[1].status, InteractionCheckStatus.insufficientData);
      expect(loadedA[1].insufficientDataMedications.single.medicationName,
          'Thuốc A');
      expect(loadedA[1].isSafe, isFalse);

      expect(loadedB, hasLength(1));
      expect(loadedB[0].status, InteractionCheckStatus.noneFound);
      expect(loadedB[0].isSafe, isTrue);
    });
  });

  group('InteractionHistoryController', () {
    test('loads per patient, records checks, updates actions and rechecks once',
        () async {
      final store = MemoryInteractionHistoryStore();
      var now = DateTime.utc(2026, 12, 2, 10, 0);
      final controller = InteractionHistoryController(
        store,
        clock: () => now,
      );
      final interactionRepo = _FakeInteractionRepo();
      final medRepo = InMemoryMedicationRepository(seed: [
        const Medication(
          id: 'm1',
          catalogId: '101',
          name: 'Paracetamol 500mg',
          activeIngredient: 'Paracetamol',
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
          catalogId: '202',
          name: 'Losartan 50mg',
          activeIngredient: 'Losartan',
          strength: '50mg',
          dosePerIntake: 1,
          unit: 'viên',
          frequency: DoseFrequency.once,
          times: [DoseTime(8, 0)],
          daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
          timing: IntakeTiming.afterMeal,
          status: MedicationStatus.active,
        ),
      ]);
      final medController = MedicationController(
        medRepo,
        interactionCheckRepository: interactionRepo,
        onInteractionChecked: ({
          required patientId,
          required result,
          required medicationNames,
        }) {
          controller.recordCheck(
            patientId: patientId,
            result: result,
            medicationNames: medicationNames,
          );
        },
      );
      await medController.load();

      await controller.setPatient('patient-1');
      expect(controller.items, isEmpty);

      interactionRepo.nextResult = const InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: [],
        insufficientDataMedications: [
          InsufficientDataMedication(
            medicationId: 202,
            medicationName: 'Losartan 50mg',
            reason: 'Chưa đủ dữ liệu hoạt chất',
          ),
        ],
      );
      final ok = await controller.recheckNow(medController);
      expect(ok, isTrue);
      expect(interactionRepo.calls, 1);
      expect(interactionRepo.lastMedicationIds, [101, 202]);
      expect(controller.items, hasLength(1));
      expect(controller.items.single.status,
          InteractionCheckStatus.insufficientData);
      expect(controller.items.single.isSafe, isFalse);

      await controller.updateUserActions(
        controller.items.single.id,
        ['Đã hỏi ý kiến bác sĩ', 'Theo dõi triệu chứng'],
      );
      expect(
        controller.items.single.userActions,
        ['Đã hỏi ý kiến bác sĩ', 'Theo dõi triệu chứng'],
      );

      // Switching to another patient clears current items.
      await controller.setPatient('patient-2');
      expect(controller.items, isEmpty);

      // Switching back restores persisted items with userActions.
      await controller.setPatient('patient-1');
      expect(controller.items, hasLength(1));
      expect(
        controller.items.single.userActions,
        ['Đã hỏi ý kiến bác sĩ', 'Theo dõi triệu chứng'],
      );
    });
  });
}
