import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication_failure.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/add_medication_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/medication_confirm_view.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'medication_screens_test.dart' show RecordingRepository;

void main() {
  for (final scanned in [true, false]) {
    testWidgets(
        'simple add keeps appearance when revisiting confirmation (scan=$scanned)',
        (tester) async {
      final repository = RecordingRepository();
      final controller = MedicationController(repository);
      final mode = SimpleModeController();
      addTearDown(controller.dispose);
      addTearDown(mode.dispose);
      await mode.setEnabled(true);
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(SimpleModeScope(
          controller: mode,
          child: MedicationScope(
              controller: controller,
              child: MaterialApp(
                  home: AddMedicationScreen(
                      scannedDrug: scanned
                          ? const DrugCatalogItem(
                              id: 'sample-para',
                              name: 'Paracetamol',
                              activeIngredient: 'Paracetamol',
                              strength: '500 mg',
                              dosageForm: 'Viên nén',
                              unit: 'viên',
                            )
                          : null)))));
      if (!scanned) {
        await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'para');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Paracetamol 500mg').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xác nhận thuốc'));
        await tester.pumpAndSettle();
      }
      Future<MedicationConfirmView> confirm() async {
        await tester.tap(find.text('Tiếp tục'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('change-pill-appearance')), findsNothing);
        return tester
            .widget<MedicationConfirmView>(find.byType(MedicationConfirmView));
      }

      final first = await confirm();
      expect(first.shape, PillShape.capsule);
      expect(first.color, isNotNull);
      await tester.tap(find.byKey(const Key('confirm-edit')));
      await tester.pumpAndSettle();
      final second = await confirm();
      expect((second.shape, second.color), (first.shape, first.color));
      await mode.setEnabled(false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-pill-appearance')), findsOneWidget);
      if (scanned) {
        await mode.setEnabled(true);
        await tester.pumpAndSettle();
        repository.failNextAdd =
            const MedicationFailure(MedicationFailureKind.network);
        for (var attempt = 0; attempt < 2; attempt++) {
          await tester.tap(find.byKey(const Key('confirm-add')));
          await tester.pumpAndSettle();
        }
        final stored = (await repository.fetchAll())
            .singleWhere((m) => m.catalogId == 'sample-para');
        expect(
            (stored.pillShape, stored.pillColor), (first.shape, first.color));
        expect(repository.addCalls, hasLength(2));
        for (final (draft, _) in repository.addCalls) {
          expect(
              (draft.pillShape, draft.pillColor), (first.shape, first.color));
        }
      }
    });
  }

  testWidgets(
      'add form has no camera entry; the drug comes from the catalog (AC16)',
      (tester) async {
    final repository = RecordingRepository();
    final controller = MedicationController(repository);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MedicationScope(
      controller: controller,
      child: const MaterialApp(home: AddMedicationScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Quét vỏ thuốc'), findsNothing);
    expect(find.text('hoặc nhập thủ công'), findsNothing);
    expect(find.text('Thuốc'), findsOneWidget);
    expect(repository.addCalls, isEmpty);
  });

  Future<void> openScreen(WidgetTester tester) async {
    final controller = MedicationController(RecordingRepository());
    addTearDown(controller.dispose);
    await tester.pumpWidget(MedicationScope(
      controller: controller,
      child: MaterialApp(home: Builder(builder: (context) {
        return Scaffold(
            body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const AddMedicationScreen(
              scannedDrug: DrugCatalogItem(
                id: '1',
                name: 'Paracetamol',
                activeIngredient: 'Paracetamol',
                strength: '500 mg',
                dosageForm: 'Viên nén',
                unit: 'viên',
              ),
            ),
          )),
          child: const Text('Mở'),
        ));
      })),
    ));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('unchanged scan schedule exits without a dialog', (tester) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Mở'), findsOneWidget);
    expect(find.text('Bỏ thông tin đã nhập?'), findsNothing);
  });

  testWidgets('changed scan schedule stays on cancel and exits on confirm',
      (tester) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Tăng liều'));
    await tester.pump();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ thông tin đã nhập?'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục nhập'));
    await tester.pumpAndSettle();
    expect(find.text('2 viên'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ'));
    await tester.pumpAndSettle();
    expect(find.text('Mở'), findsOneWidget);
    expect(find.text('Bỏ thông tin đã nhập?'), findsNothing);
  });
}
