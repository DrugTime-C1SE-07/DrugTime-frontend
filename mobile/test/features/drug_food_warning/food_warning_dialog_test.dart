import 'package:drugtime_mobile/features/drug_food_warning/data/repositories/in_memory_food_interaction_repository.dart';
import 'package:drugtime_mobile/features/drug_food_warning/domain/entities/drug_food_interaction.dart';
import 'package:drugtime_mobile/features/drug_food_warning/presentation/widgets/food_warning_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _buildTestApp(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => child,
            ),
            child: const Text('Open Dialog'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('FoodWarningDialog Widget Tests', () {
    testWidgets('Renders collapsed cards by default with down arrow', (tester) async {
      const result = DrugFoodInteractionResult(
        status: FoodInteractionStatus.found,
        warnings: [
          InMemoryFoodInteractionRepository.atorvastatinGrapefruit,
        ],
      );

      await tester.pumpWidget(_buildTestApp(const FoodWarningDialog(result: result)));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Header is rendered for severity 3 (Nghiêm trọng)
      expect(find.text('TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO'), findsOneWidget);
      expect(find.text('Phát hiện 1 lưu ý tương tác thức ăn:'), findsOneWidget);

      // Card collapsed state
      expect(find.text('MỨC 3'), findsOneWidget);
      expect(find.text('Nghiêm trọng · Trái cây có múi'), findsOneWidget);
      expect(find.textContaining('Atorvastatin 20mg'), findsOneWidget);
      expect(find.textContaining('Bưởi chùm'), findsOneWidget);

      // Down arrow is present
      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);

      // Details are NOT shown when collapsed
      expect(find.text('• Nguy cơ:'), findsNothing);
      expect(find.text('• Khuyến nghị:'), findsNothing);

      // Disclaimer is always visible
      expect(find.text(nfr03Disclaimer), findsOneWidget);
    });

    testWidgets('Tapping card expands details with 92px label alignment and up arrow', (tester) async {
      const result = DrugFoodInteractionResult(
        status: FoodInteractionStatus.found,
        warnings: [
          InMemoryFoodInteractionRepository.atorvastatinGrapefruit,
        ],
      );

      await tester.pumpWidget(_buildTestApp(const FoodWarningDialog(result: result)));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('food_warning_toggle_df-atorvastatin-grapefruit')));
      await tester.pumpAndSettle();

      // Mũi tên xuống xoay nửa vòng thành mũi tên lên khi mở rộng.
      expect(
          tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
          .5);
      expect(find.text('• Nguy cơ:'), findsOneWidget);
      expect(find.text('• Khuyến nghị:'), findsOneWidget);
      expect(find.textContaining('CYP3A4'), findsOneWidget);
      expect(find.textContaining('Tránh ăn bưởi chùm'), findsOneWidget);
      expect(find.textContaining('Dược thư Quốc gia'), findsOneWidget);

      final labelContainers = find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == 92,
      );
      expect(labelContainers, findsNWidgets(2));

      await tester.tap(find.byKey(const Key('food_warning_toggle_df-atorvastatin-grapefruit')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
      expect(find.text('• Nguy cơ:'), findsNothing);
    });

    testWidgets('All 4 backend severity levels (4..1) render expected header & tags', (tester) async {
      const cases = [
        (
          InMemoryFoodInteractionRepository.metforminAlcohol,
          'CẢNH BÁO CHỐNG CHỈ ĐỊNH THỰC PHẨM',
          'MỨC 4',
          'Chống chỉ định · Đồ uống có cồn',
        ),
        (
          InMemoryFoodInteractionRepository.atorvastatinGrapefruit,
          'TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO',
          'MỨC 3',
          'Nghiêm trọng · Trái cây có múi',
        ),
        (
          InMemoryFoodInteractionRepository.ciprofloxacinDairy,
          'THẬN TRỌNG PHÂN CÁCH GIỜ ĂN',
          'MỨC 2',
          'Thận trọng · Sữa & Chế phẩm canxi',
        ),
        (
          InMemoryFoodInteractionRepository.warfarinVitaminK,
          'LƯU Ý CHẾ ĐỘ ĂN UỐNG',
          'MỨC 1',
          'Theo dõi · Rau xanh giàu Vitamin K',
        ),
      ];

      for (final (item, header, tag, subtitle) in cases) {
        final result = DrugFoodInteractionResult(
          status: FoodInteractionStatus.found,
          warnings: [item],
        );
        await tester.pumpWidget(_buildTestApp(FoodWarningDialog(result: result)));
        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        expect(find.text(header), findsOneWidget);
        expect(find.text(tag), findsOneWidget);
        expect(find.text(subtitle), findsOneWidget);
        expect(find.text(nfr03Disclaimer), findsOneWidget);

        await tester.tap(find.byKey(const Key('food_warning_back_button')));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Hides empty foodCategory and empty recommendation from real DB payload', (tester) async {
      const dbItem = FoodWarningItem(
        id: '77-912',
        medicationName: 'Rodogyl',
        activeIngredient: 'Metronidazol',
        foodName: 'Rượu',
        foodCategory: '',
        severity: FoodInteractionSeverity.contraindicated,
        mechanismAndRisk: 'Phản ứng giống disulfiram gây đỏ bừng mặt, nôn ói.',
        recommendation: '',
        timingAdvice: null,
        source: 'Dược thư Quốc gia',
        catalogId: 1007,
      );
      const result = DrugFoodInteractionResult(
        status: FoodInteractionStatus.found,
        warnings: [dbItem],
      );

      await tester.pumpWidget(_buildTestApp(const FoodWarningDialog(result: result)));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Chống chỉ định'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);

      await tester.tap(find.byKey(const Key('food_warning_toggle_77-912')));
      await tester.pumpAndSettle();

      expect(find.text('• Nguy cơ:'), findsOneWidget);
      expect(find.text('• Khuyến nghị:'), findsNothing);
      expect(find.textContaining('Nguồn tham khảo: Dược thư Quốc gia'), findsOneWidget);
    });

    testWidgets('Displays insufficient data medications if present', (tester) async {
      const result = DrugFoodInteractionResult(
        status: FoodInteractionStatus.found,
        warnings: [
          InMemoryFoodInteractionRepository.ciprofloxacinDairy,
        ],
        insufficientDataMedications: ['Thuốc Đông Y Tự Kê'],
      );

      await tester.pumpWidget(_buildTestApp(const FoodWarningDialog(result: result)));
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Thuốc chưa đủ dữ liệu hoạt chất để đối soát:'), findsOneWidget);
      expect(find.text('• Thuốc Đông Y Tự Kê'), findsOneWidget);
    });

    testWidgets('showFoodInsufficientDataDialog renders disclaimer and returns user choice', (tester) async {
      bool? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await showFoodInsufficientDataDialog(
                    context,
                    const DrugFoodInteractionResult(
                      status: FoodInteractionStatus.insufficientData,
                      warnings: [],
                      insufficientDataMedications: ['Thảo dược X'],
                    ),
                  );
                },
                child: const Text('Open Insufficient'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Insufficient'));
      await tester.pumpAndSettle();

      expect(find.text('Chưa đủ dữ liệu kiểm tra thức ăn'), findsOneWidget);
      expect(find.text('• Thảo dược X'), findsOneWidget);
      expect(find.text(nfr03Disclaimer), findsOneWidget);

      await tester.tap(find.byKey(const Key('food_insufficient_proceed_button')));
      await tester.pumpAndSettle();
      expect(dialogResult, isTrue);
    });

    testWidgets('Clicking Quay lại chỉnh sửa pops false', (tester) async {
      bool? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await showFoodWarningDialog(
                    context,
                    const DrugFoodInteractionResult(
                      status: FoodInteractionStatus.found,
                      warnings: [InMemoryFoodInteractionRepository.warfarinVitaminK],
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('food_warning_back_button')));
      await tester.pumpAndSettle();

      expect(dialogResult, isFalse);
    });

    testWidgets('Clicking Tôi đã hiểu và tiếp tục pops true', (tester) async {
      bool? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await showFoodWarningDialog(
                    context,
                    const DrugFoodInteractionResult(
                      status: FoodInteractionStatus.found,
                      warnings: [InMemoryFoodInteractionRepository.warfarinVitaminK],
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('food_warning_proceed_button')));
      await tester.pumpAndSettle();

      expect(dialogResult, isTrue);
    });
  });
}
