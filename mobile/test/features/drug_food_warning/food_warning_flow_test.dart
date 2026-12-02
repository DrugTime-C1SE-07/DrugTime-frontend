import 'dart:convert';

import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/drug_food_warning/data/repositories/in_memory_food_interaction_repository.dart';
import 'package:drugtime_mobile/features/drug_food_warning/data/repositories/remote_food_interaction_repository.dart';
import 'package:drugtime_mobile/features/drug_food_warning/domain/entities/drug_food_interaction.dart';
import 'package:drugtime_mobile/features/interaction_check/data/repositories/in_memory_interaction_check_repository.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart'
    hide nfr03Disclaimer;
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/add_medication_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/edit_medication_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FoodTestMedicationRepository extends InMemoryMedicationRepository {
  FoodTestMedicationRepository({super.seed});

  @override
  Future<List<DrugCatalogItem>> searchCatalog(String query) async {
    return const [
      DrugCatalogItem(
        id: '101',
        name: 'Atorvastatin 20mg',
        activeIngredient: 'Atorvastatin',
        strength: '20 mg',
        dosageForm: 'Viên nén',
      ),
      DrugCatalogItem(
        id: '201',
        name: 'Paracetamol 500mg',
        activeIngredient: 'Paracetamol',
        strength: '500 mg',
        dosageForm: 'Viên nén',
      ),
    ];
  }
}

AuthController _signedInAuth({String userId = 'patient-uuid-1'}) =>
    AuthController(
      InMemoryAuthRepository(
        simulatedDelay: Duration.zero,
        initialSession: AuthSession(
          userId: userId,
          accessToken: 'test-token',
          expiresAt: DateTime.now().add(const Duration(days: 10)),
          profileComplete: true,
        ),
      ),
    );

Future<void> _confirmDrugIfPresent(WidgetTester tester) async {
  final confirmBtn = find.text('Xác nhận thuốc');
  if (confirmBtn.evaluate().isNotEmpty) {
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
  }
}

Future<void> _advanceAndConfirmAdd(WidgetTester tester) async {
  while (find.text('Tiếp tục').evaluate().isNotEmpty) {
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(find.byKey(const Key('confirm-add')));
  await tester.tap(find.byKey(const Key('confirm-add')));
  await tester.pumpAndSettle();
}

void main() {
  group('Food Warning Flow on Add/Edit Medication', () {
    testWidgets(
        'AddMedicationScreen shows food warning dialog when food interaction found, cancels on back, saves on proceed',
        (tester) async {
      final medRepo = FoodTestMedicationRepository(seed: const []);
      final medController = MedicationController(
        medRepo,
        interactionCheckRepository: InMemoryInteractionCheckRepository(),
      );
      final authController = _signedInAuth();
      final foodRepo = InMemoryFoodInteractionRepository();

      await tester.pumpWidget(
        AuthScope(
          controller: authController,
          child: MedicationScope(
            controller: medController,
            child: MaterialApp(
              home: AddMedicationScreen(
                foodInteractionRepository: foodRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open catalog sheet
      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'ator');
      await tester.pumpAndSettle();

      // Select Atorvastatin (matches grapefruit warning)
      await tester.tap(find.text('Atorvastatin 20mg'));
      await tester.pumpAndSettle();
      await _confirmDrugIfPresent(tester);
      await _advanceAndConfirmAdd(tester);

      // Food warning dialog should appear
      expect(find.text('TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO'), findsOneWidget);
      expect(find.textContaining('Bưởi chùm'), findsOneWidget);

      // Tap "Quay lại chỉnh sửa" -> cancels save
      await tester.tap(find.byKey(const Key('food_warning_back_button')));
      await tester.pumpAndSettle();

      // Still on AddMedicationScreen, medication was not added
      expect(find.byKey(const Key('confirm-add')), findsOneWidget);
      expect(medController.medications.any((m) => m.name == 'Atorvastatin 20mg'), isFalse);

      // Tap Save again
      await tester.tap(find.byKey(const Key('confirm-add')));
      await tester.pumpAndSettle();

      // Tap "Tôi đã hiểu và tiếp tục" -> proceeds to save
      await tester.tap(find.byKey(const Key('food_warning_proceed_button')));
      await tester.pumpAndSettle();

      // Medication should now be saved!
      expect(medController.medications.any((m) => m.name == 'Atorvastatin 20mg'), isTrue);
    });

    testWidgets(
        'EditMedicationScreen triggers food warning dialog when saving medication with food interaction',
        (tester) async {
      const existing = Medication(
        id: 'med-atorvastatin-1',
        catalogId: '101',
        name: 'Atorvastatin 20mg',
        activeIngredient: 'Atorvastatin',
        strength: '20 mg',
        unit: 'viên',
        dosePerIntake: 1,
        frequency: DoseFrequency.once,
        timing: IntakeTiming.afterMeal,
      );

      final medRepo = InMemoryMedicationRepository(seed: [existing]);
      final medController = MedicationController(
        medRepo,
        interactionCheckRepository: InMemoryInteractionCheckRepository(),
      );
      await medController.load();

      final authController = _signedInAuth();
      final foodRepo = InMemoryFoodInteractionRepository();

      await tester.pumpWidget(
        AuthScope(
          controller: authController,
          child: MedicationScope(
            controller: medController,
            child: MaterialApp(
              home: EditMedicationScreen(
                medication: existing,
                foodInteractionRepository: foodRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Modify a clinical field (timing) before tapping "Lưu" (AC9/AC10)
      await tester.scrollUntilVisible(
        find.text('Trước ăn'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trước ăn'));
      await tester.pumpAndSettle();

      // Tap "Lưu" button in EditMedicationScreen
      await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
      await tester.pumpAndSettle();

      // Food warning dialog should appear
      expect(find.text('TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO'), findsOneWidget);
      expect(find.textContaining('Bưởi chùm'), findsOneWidget);

      // Tap "Tôi đã hiểu và tiếp tục"
      await tester.tap(find.byKey(const Key('food_warning_proceed_button')));
      await tester.pumpAndSettle();

      expect(find.text('TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO'), findsNothing);
    });

    testWidgets(
        'AddMedicationScreen shows network error dialog when food check fails with exception',
        (tester) async {
      final medRepo = FoodTestMedicationRepository(seed: const []);
      final medController = MedicationController(
        medRepo,
        interactionCheckRepository: InMemoryInteractionCheckRepository(),
      );
      final authController = _signedInAuth();
      final foodRepo = InMemoryFoodInteractionRepository(
        onCheck: ({
          required String patientId,
          String? medicationName,
          String? activeIngredient,
          int? catalogId,
          List<int>? medicationIds,
        }) async {
          throw Exception('Connection failed');
        },
      );

      await tester.pumpWidget(
        AuthScope(
          controller: authController,
          child: MedicationScope(
            controller: medController,
            child: MaterialApp(
              home: AddMedicationScreen(
                foodInteractionRepository: foodRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open catalog sheet & select drug
      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'ator');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atorvastatin 20mg'));
      await tester.pumpAndSettle();
      await _confirmDrugIfPresent(tester);
      await _advanceAndConfirmAdd(tester);

      // Network error dialog should appear
      expect(find.text('Không thể kiểm tra thức ăn'), findsOneWidget);
      expect(find.text('Vẫn tiếp tục lưu'), findsOneWidget);

      // Tap "Vẫn tiếp tục lưu"
      await tester.tap(find.text('Vẫn tiếp tục lưu'));
      await tester.pumpAndSettle();

      // Saved successfully
      expect(medController.medications.any((m) => m.name == 'Atorvastatin 20mg'), isTrue);
    });

    testWidgets(
        'AddMedicationScreen uses MedicationController RemoteFoodInteractionRepository when widget override is null',
        (tester) async {
      String? capturedPath;
      String? capturedBody;
      final api = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        httpClient: MockClient((request) async {
          capturedPath = request.url.path;
          capturedBody = request.body;
          return http.Response(
            jsonEncode({
              'patient_id': 'patient-uuid-1',
              'as_of': '2026-12-02T10:15:00+07:00',
              'status': 'co_tuong_tac',
              'medications': [
                {
                  'medication': {
                    'id': 201,
                    'name': 'Paracetamol 500mg',
                    'active_ingredient': 'Paracetamol',
                    'strength_text': '500 mg',
                    'dosage_form': 'Viên nén',
                  },
                  'status': 'co_tuong_tac',
                  'ingredients': [
                    {'id': 5, 'standard_name': 'Paracetamol'},
                  ],
                  'warnings': [
                    {
                      'rule_id': 99,
                      'version_id': 1,
                      'ingredient': {'id': 5, 'standard_name': 'Paracetamol'},
                      'food_to_avoid': 'Rượu bia',
                      'severity_level': 4,
                      'reason': 'Tăng nguy cơ độc gan',
                      'source': 'Dược thư Quốc gia',
                    },
                  ],
                },
              ],
              'disclaimer': nfr03Disclaimer,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final medRepo = FoodTestMedicationRepository(seed: const []);
      final medController = MedicationController(
        medRepo,
        interactionCheckRepository: InMemoryInteractionCheckRepository(),
        foodInteractionRepository: RemoteFoodInteractionRepository(api),
      );
      final authController = _signedInAuth();
      await authController.initSession();

      await tester.pumpWidget(
        AuthScope(
          controller: authController,
          child: MedicationScope(
            controller: medController,
            child: const MaterialApp(
              home: AddMedicationScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'para');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paracetamol 500mg'));
      await tester.pumpAndSettle();
      await _confirmDrugIfPresent(tester);
      await _advanceAndConfirmAdd(tester);

      expect(capturedPath, '/patients/patient-uuid-1/food-interaction-checks');
      expect(jsonDecode(capturedBody!), {'candidate_medication_id': 201});

      // Remote response severity 4 -> Contraindicated red dialog
      expect(find.text('CẢNH BÁO CHỐNG CHỈ ĐỊNH THỰC PHẨM'), findsOneWidget);
      expect(find.textContaining('Rượu bia'), findsOneWidget);

      await tester.tap(find.byKey(const Key('food_warning_proceed_button')));
      await tester.pumpAndSettle();
      expect(medController.medications.any((m) => m.name == 'Paracetamol 500mg'), isTrue);
    });

    testWidgets(
        'Q1: shows food insufficient data dialog once when drug-drug did not report insufficient data',
        (tester) async {
      final medRepo = FoodTestMedicationRepository(seed: const []);
      final foodRepo = InMemoryFoodInteractionRepository(
        stubResult: const DrugFoodInteractionResult(
          status: FoodInteractionStatus.insufficientData,
          warnings: [],
          insufficientDataMedications: ['Paracetamol 500mg'],
        ),
      );

      final medControllerA = MedicationController(
        medRepo,
        interactionCheckRepository: InMemoryInteractionCheckRepository(),
        foodInteractionRepository: foodRepo,
      );
      await tester.pumpWidget(
        AuthScope(
          controller: _signedInAuth(),
          child: MedicationScope(
            controller: medControllerA,
            child: const MaterialApp(home: AddMedicationScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'para');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paracetamol 500mg'));
      await tester.pumpAndSettle();
      await _confirmDrugIfPresent(tester);
      await _advanceAndConfirmAdd(tester);

      expect(find.text('Chưa đủ dữ liệu kiểm tra thức ăn'), findsOneWidget);
      await tester.tap(find.byKey(const Key('food_insufficient_proceed_button')));
      await tester.pumpAndSettle();
      expect(medControllerA.medications.any((m) => m.name == 'Paracetamol 500mg'), isTrue);
    });

    testWidgets(
        'Q1: skips duplicate food insufficient data dialog when drug-drug already reported insufficient data',
        (tester) async {
      final medRepoB = FoodTestMedicationRepository(seed: const []);
      final foodRepo = InMemoryFoodInteractionRepository(
        stubResult: const DrugFoodInteractionResult(
          status: FoodInteractionStatus.insufficientData,
          warnings: [],
          insufficientDataMedications: ['Paracetamol 500mg'],
        ),
      );
      final medControllerB = MedicationController(
        medRepoB,
        interactionCheckRepository: InMemoryInteractionCheckRepository(
          stubResult: const InteractionCheckResult(
            status: InteractionCheckStatus.insufficientData,
            interactions: [],
            insufficientDataMedications: [
              InsufficientDataMedication(
                medicationId: 201,
                medicationName: 'Paracetamol 500mg',
                reason: 'Chưa map hoạt chất',
              ),
            ],
          ),
        ),
        foodInteractionRepository: foodRepo,
      );
      await tester.pumpWidget(
        AuthScope(
          controller: _signedInAuth(),
          child: MedicationScope(
            controller: medControllerB,
            child: const MaterialApp(home: AddMedicationScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'para');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paracetamol 500mg'));
      await tester.pumpAndSettle();
      await _confirmDrugIfPresent(tester);
      await _advanceAndConfirmAdd(tester);

      // Drug-drug insufficient dialog appears
      expect(find.text('Vẫn tiếp tục lưu'), findsOneWidget);
      await tester.tap(find.text('Vẫn tiếp tục lưu'));
      await tester.pumpAndSettle();

      // Food insufficient dialog MUST NOT appear a second time; drug is already saved
      expect(find.text('Chưa đủ dữ liệu kiểm tra thức ăn'), findsNothing);
      expect(medControllerB.medications.any((m) => m.name == 'Paracetamol 500mg'), isTrue);
    });
  });
}
