import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/medication_detail_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/catalog_removal_banner.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/drug_info_sheet.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/medication_card.dart';
import 'package:drugtime_mobile/features/patient_monitor/presentation/widgets/cabinet_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Banner thuốc bị gỡ khỏi danh mục (adhoc-20261210, AC13).
Medication _med({
  CatalogStatus catalog = CatalogStatus.active,
  MedicationStatus status = MedicationStatus.active,
}) =>
    Medication(
      id: '42',
      catalogId: '1007',
      name: 'Amlodipin 5mg',
      activeIngredient: 'Amlodipin besilat',
      strength: '5 mg',
      unit: 'viên',
      dosePerIntake: 1,
      frequency: DoseFrequency.twice,
      timing: IntakeTiming.afterMeal,
      times: const [DoseTime(8, 0), DoseTime(20, 0)],
      status: status,
      catalogStatus: catalog,
      catalogRemovedAt:
          catalog == CatalogStatus.active ? null : DateTime(2026, 12, 10, 8),
    );

const _withdrawn = 'Thuốc này đã bị rút số đăng ký';
const _missing = 'Thuốc này không còn trong danh mục thuốc';
final _banner = find.byKey(const Key('catalog-removal-banner'));

Future<void> _pumpCard(WidgetTester tester, Medication m) =>
    tester.pumpWidget(MaterialApp(
        home: Scaffold(body: MedicationCard(medication: m, onTap: () {}))));

void main() {
  testWidgets('rút số đăng ký: lý do riêng trên thẻ', (tester) async {
    await _pumpCard(tester, _med(catalog: CatalogStatus.withdrawnRegistration));
    expect(_banner, findsOneWidget);
    expect(find.text(_withdrawn), findsOneWidget);
  });

  for (final status in [
    CatalogStatus.missingFromSource,
    CatalogStatus.removedByAdmin,
    CatalogStatus.unknown,
  ]) {
    testWidgets('${status.name}: câu chung "không còn trong danh mục"',
        (tester) async {
      await _pumpCard(tester, _med(catalog: status));
      expect(find.text(_missing), findsOneWidget);
    });
  }

  testWidgets('ẩn với thuốc còn trong danh mục hoặc đã ngừng', (tester) async {
    await _pumpCard(tester, _med());
    expect(_banner, findsNothing);
    await _pumpCard(
        tester,
        _med(
            catalog: CatalogStatus.withdrawnRegistration,
            status: MedicationStatus.stopped));
    expect(_banner, findsNothing);
  });

  testWidgets('chi tiết thuốc: banner đầy đủ kèm lời khuyên', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final med = _med(catalog: CatalogStatus.removedByAdmin);
    final controller =
        MedicationController(InMemoryMedicationRepository(seed: [med]));
    addTearDown(controller.dispose);
    await tester.pumpWidget(MedicationScope(
        controller: controller,
        child: MaterialApp(home: MedicationDetailScreen(medication: med))));
    await tester.pumpAndSettle();
    expect(find.text(_missing), findsOneWidget);
    expect(find.text(CatalogRemovalBanner.advice), findsOneWidget);
  });

  testWidgets('tủ thuốc người thân: có banner cho thuốc bị gỡ', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CabinetView(
            medications: [
              _med(catalog: CatalogStatus.withdrawnRegistration),
              _med().copyWith(id: '43', name: 'Metformin 500mg'),
            ],
            interactions: null,
            foodWarnings: 0,
            onOpenInteractions: () {},
          ),
        ),
      ),
    ));
    expect(_banner, findsOneWidget);
    expect(find.text(_withdrawn), findsOneWidget);
  });

  testWidgets('sheet thông tin thuốc (người thân xem): có banner khi bị gỡ',
      (tester) async {
    Future<void> open(Medication m) async {
      // Key mới: dựng lại app, không giữ sheet của lần mở trước.
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMedicationInfoSheet(context, m,
                  load: () async => DrugCatalogDetail(id: m.catalogId, name: m.name)),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(_med(catalog: CatalogStatus.withdrawnRegistration));
    expect(_banner, findsOneWidget);
    expect(find.text(_withdrawn), findsOneWidget);

    await open(_med());
    expect(_banner, findsNothing);
  });
}
