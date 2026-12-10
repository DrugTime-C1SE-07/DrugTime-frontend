import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/my_medications_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/app/theme/simple_mode_theme.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/edit_medication_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/medication_detail_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_interaction_warning_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const medication = Medication(
  id: '9',
  catalogId: '100',
  name: 'Thuốc mẫu',
  activeIngredient: 'Hoạt chất mẫu',
  strength: '5mg',
  unit: 'viên',
  dosePerIntake: 1,
  frequency: DoseFrequency.once,
  timing: IntakeTiming.afterMeal,
  times: [DoseTime(20, 0)],
  stockRemaining: 3,
);
const finding = InteractionFinding(
  ingredientAId: 1,
  ingredientAName: 'Hoạt chất A',
  ingredientBName: 'Hoạt chất B',
  medicationAId: 100,
  medicationAName: 'Thuốc mẫu',
  medicationBId: 200,
  medicationBName: 'Thuốc B',
  severityLevel: 3,
  interactionType: 'drug',
  handlingType: 'monitor',
  description: 'Đây là nội dung nguy cơ đầy đủ từ kết quả kiểm tra.',
  warningMessage: 'Đây là toàn bộ nội dung hướng dẫn từ kết quả kiểm tra.',
  source: 'Danh mục kiểm duyệt',
);

void main() {
  test('findings are matched by catalog ID instead of user medication ID', () {
    const result = InteractionCheckResult(
      status: InteractionCheckStatus.found,
      interactions: [finding],
    );
    expect(simpleMedicationFindings(result, medication), [finding]);
    expect(
        simpleMedicationFindings(result, medication.copyWith(catalogId: '9')),
        isEmpty);
  });

  testWidgets('warning renders full text and source', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildSimpleModeTheme(),
      home: const SimpleInteractionWarningScreen(
          findings: [finding], disclaimer: 'Thông tin tham khảo'),
    ));
    expect(find.text(finding.description), findsOneWidget);
    expect(find.text(finding.warningMessage), findsOneWidget);
    expect(find.text('Nguồn: ${finding.source}'), findsOneWidget);
    expect(find.text('Tôi đã hiểu'), findsOneWidget);
  });

  Future<void> showSimple(WidgetTester tester, Widget child) async {
    final mode = SimpleModeController();
    addTearDown(mode.dispose);
    await mode.setEnabled(true);
    await tester.pumpWidget(SimpleModeScope(
      controller: mode,
      child: MaterialApp(theme: buildSimpleModeTheme(), home: child),
    ));
  }

  testWidgets(
      'medication list groups by current status and moves stopped items',
      (tester) async {
    final stopped = medication.copyWith(
      id: '10',
      name: 'Thuốc mẫu đã ngừng',
      status: MedicationStatus.stopped,
    );
    final controller = MedicationController(
      InMemoryMedicationRepository(seed: [stopped, medication]),
    );
    addTearDown(controller.dispose);
    await controller.load();
    await showSimple(
      tester,
      MedicationScope(
        controller: controller,
        child: const MyMedicationsScreen(),
      ),
    );
    final activeHeader = find.text('Đang dùng');
    final stoppedHeader = find.text('Đã ngừng');
    final activeCard = find.byKey(const ValueKey('simple-medication-9'));
    final stoppedCard = find.byKey(const ValueKey('simple-medication-10'));
    expect(tester.getTopLeft(activeHeader).dy,
        lessThan(tester.getTopLeft(activeCard).dy));
    expect(tester.getTopLeft(activeCard).dy,
        lessThan(tester.getTopLeft(stoppedHeader).dy));
    expect(tester.getTopLeft(stoppedHeader).dy,
        lessThan(tester.getTopLeft(stoppedCard).dy));

    await controller.setStopped(medication.id, true);
    await tester.pumpAndSettle();
    expect(activeHeader, findsNothing);
    expect(tester.getTopLeft(stoppedHeader).dy,
        lessThan(tester.getTopLeft(activeCard).dy));
  });

  testWidgets('detail separates edit and stop and omits absent warnings',
      (tester) async {
    await showSimple(
        tester, const MedicationDetailScreen(medication: medication));
    expect(find.text('Sửa thuốc'), findsOneWidget);
    expect(find.text('Ngừng thuốc'), findsOneWidget);
    expect(find.text('Cảnh báo tương tác'), findsNothing);
    await tester.tap(find.text('Ngừng thuốc'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận ngừng'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(find.text('Ngừng thuốc'), findsOneWidget);
  });

  testWidgets('edit keeps the medication name read-only and shows days',
      (tester) async {
    await showSimple(
        tester, const EditMedicationScreen(medication: medication));
    expect(find.text('Sửa thông tin thuốc'), findsOneWidget);
    expect(find.text('Thuốc mẫu'), findsOneWidget);
    expect(find.text('Đổi'), findsNothing);
    await tester.tap(find.byTooltip('Tăng liều'));
    await tester.pumpAndSettle();
    expect(find.text('1,5 viên'), findsOneWidget);
    final sunday = find.text('CN');
    await tester.scrollUntilVisible(sunday, 100);
    expect(sunday, findsOneWidget);
    final monday = find.widgetWithText(FilterChip, 'T2');
    await tester.ensureVisible(monday);
    await tester.tap(monday);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(monday).selected, isFalse);
  });
}
