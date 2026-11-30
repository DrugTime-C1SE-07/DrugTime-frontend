import 'dart:convert';

import 'package:drugtime_mobile/app/theme/app_theme.dart';
import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_caregiver_repository.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_family_link_repository.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/family_link_scope.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/invite_link_controller.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/linked_patients_controller.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/drug_catalog_sheet.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/drug_info_sheet.dart';
import 'package:drugtime_mobile/features/patient_monitor/data/patient_monitor_repository.dart';
import 'package:drugtime_mobile/features/patient_monitor/domain/monitor_models.dart';
import 'package:drugtime_mobile/features/patient_monitor/presentation/patient_monitor_controller.dart';
import 'package:drugtime_mobile/features/patient_monitor/presentation/patient_monitor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'patient_monitor_screen_test.dart' show Day, ScreenRepo, screenNow;

class LookupRepo extends PatientMonitorRepository {
  LookupRepo({this.lookupStatus = 200, this.emptySearch = false})
      : super(ApiClient(
          baseUrl: Uri.parse('https://test.invalid'),
          httpClient: MockClient((r) async => _active!._handleRequest(r)),
        ));

  int lookupStatus;
  bool emptySearch;
  final List<Uri> requestedUrls = [];
  static LookupRepo? _active;

  Future<http.Response> _handleRequest(http.Request r) async {
    requestedUrls.add(r.url);
    if (lookupStatus >= 400) {
      return http.Response(
        jsonEncode({'detail': lookupStatus == 403 ? 'khong_co_quyen' : 'error'}),
        lookupStatus,
        headers: {'content-type': 'application/json'},
      );
    }
    if (r.url.path == '/patients/mother/catalog/medications') {
      return http.Response(
        jsonEncode({
          'items': emptySearch
              ? const []
              : [
                  {
                    'id': 10,
                    'name': 'Losartan 50mg',
                    'active_ingredient': 'Losartan potassium',
                    'strength_text': '50 mg',
                    'dosage_form': 'Viên nén',
                  }
                ]
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (r.url.path == '/patients/mother/catalog/medications/10') {
      return http.Response(
        jsonEncode({
          'id': 10,
          'name': 'Losartan 50mg',
          'active_ingredient': 'Losartan potassium',
          'strength_text': '50 mg',
          'dosage_form': 'Viên nén',
          'packaging_spec': 'Hộp 3 vỉ x 10 viên',
          'manufacturer_name': 'Stada',
          'manufacturer_country': 'Việt Nam',
          'source': 'dav_drugbank',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response(
      jsonEncode({'detail': 'not found'}),
      404,
      headers: {'content-type': 'application/json'},
    );
  }

  @override
  Future<List<LinkedPatient>> patients() async {
    _active = this;
    return const [LinkedPatient(id: 'mother', name: 'Mẹ Hoa')];
  }

  @override
  Future<MonitorSnapshot> today(String patientId,
      {required DateTime now, bool includeMedications = true}) async {
    _active = this;
    return ScreenRepo(day: Day.ok).today(patientId,
        now: now, includeMedications: includeMedications);
  }

  @override
  Future<InteractionCheckResult> interactions(String patientId) async =>
      const InteractionCheckResult(
          status: InteractionCheckStatus.noneFound, interactions: []);

  @override
  Future<Map<String, dynamic>> foodInteractions(String patientId) async => {
        'patient_id': patientId,
        'status': 'da_kiem_tra_khong_thay',
        'medications': const [],
      };
}

Future<PatientMonitorController> _pumpCabinet(
    WidgetTester tester, LookupRepo repo) async {
  tester.view.physicalSize = const Size(430, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  final controller = PatientMonitorController(repo, clock: () => screenNow);
  final invites = InviteLinkController();
  addTearDown(controller.dispose);
  addTearDown(invites.dispose);

  controller.setSession('Nam', available: true);
  await controller.loadHub();
  await controller.select('mother');

  await tester.pumpWidget(FamilyLinkScope(
    repository: InMemoryFamilyLinkRepository(),
    caregivers: InMemoryCaregiverRepository(),
    invites: invites,
    monitor: controller,
    child: MaterialApp(
      theme: buildAppTheme(),
      home: const PatientMonitorScreen(patientId: 'mother'),
    ),
  ));
  await tester.pumpAndSettle();

  await tester.tap(find.byKey(const Key('quick-cabinet')));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  group('5.18 FM Lookup & Cabinet Tap Tests (PB26)', () {
    testWidgets(
        'TC-FE-01/02: Tapping cabinet medication opens patient-scoped DrugInfoSheet (S07-M2i)',
        (tester) async {
      final repo = LookupRepo();
      await _pumpCabinet(tester, repo);

      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();

      expect(find.byType(DrugInfoSheet), findsOneWidget);
      expect(find.text('Losartan potassium'), findsOneWidget);
      expect(find.text('Hộp 3 vỉ x 10 viên'), findsOneWidget);
      expect(find.text('Stada'), findsOneWidget);
      expect(find.text('Việt Nam'), findsOneWidget);
      expect(
        repo.requestedUrls
            .any((u) => u.path == '/patients/mother/catalog/medications/10'),
        isTrue,
      );
      expect(
        repo.requestedUrls.any((u) => u.path == '/catalog/medications/10'),
        isFalse,
      );
    });

    testWidgets(
        'TC-FE-03/04: Cabinet lookup button opens DrugCatalogSheet (3.05) and opens read-only DrugInfoSheet',
        (tester) async {
      final repo = LookupRepo();
      await _pumpCabinet(tester, repo);

      final lookupBtn = find.byKey(const Key('cabinet-lookup-button'));
      expect(lookupBtn, findsOneWidget);

      await tester.tap(lookupBtn);
      await tester.pumpAndSettle();

      expect(find.byType(DrugCatalogSheet), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Losartan');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(
        repo.requestedUrls
            .any((u) => u.path == '/patients/mother/catalog/medications'),
        isTrue,
      );
      expect(
        repo.requestedUrls.any((u) => u.path == '/catalog/medications'),
        isFalse,
      );
      expect(find.text('Losartan 50mg'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('drug-candidate-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();

      expect(find.byType(DrugInfoSheet), findsOneWidget);
      expect(find.text('Hộp 3 vỉ x 10 viên'), findsOneWidget);
      expect(
        repo.requestedUrls
            .any((u) => u.path == '/patients/mother/catalog/medications/10'),
        isTrue,
      );
    });

    testWidgets(
        'TC-FE-04e: Empty catalog search renders empty state (S07-M1e)',
        (tester) async {
      final repo = LookupRepo(emptySearch: true);
      await _pumpCabinet(tester, repo);

      await tester.tap(find.byKey(const Key('cabinet-lookup-button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'KhongCoThuoc');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Không tìm thấy thuốc phù hợp'), findsOneWidget);
    });

    testWidgets('TC-FE-05: Strict read-only verification (QD-27)',
        (tester) async {
      final repo = LookupRepo();
      await _pumpCabinet(tester, repo);

      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.byIcon(Icons.add), findsNothing);

      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();
      expect(find.byType(DrugInfoSheet), findsOneWidget);
      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.byIcon(Icons.add), findsNothing);
    });

    testWidgets(
        'TC-FE-06a: 403 on patient-scoped detail lookup triggers revoke and LostAccessView (R8)',
        (tester) async {
      final repo = LookupRepo(lookupStatus: 403);
      final controller = await _pumpCabinet(tester, repo);

      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();

      expect(controller.denied, isTrue);
      expect(find.byKey(const Key('monitor-lost')), findsOneWidget);
    });

    testWidgets(
        'TC-FE-06b: 403 on patient-scoped catalog search triggers revoke and LostAccessView (R8)',
        (tester) async {
      final repo = LookupRepo(lookupStatus: 403);
      final controller = await _pumpCabinet(tester, repo);

      await tester.tap(find.byKey(const Key('cabinet-lookup-button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Losartan');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(controller.denied, isTrue);
      expect(find.byKey(const Key('monitor-lost')), findsOneWidget);
    });

    testWidgets(
        'TC-FE-07: Network/server error in DrugCatalogSheet allows retry',
        (tester) async {
      final repo = LookupRepo(lookupStatus: 500);
      await _pumpCabinet(tester, repo);

      await tester.tap(find.byKey(const Key('cabinet-lookup-button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Losartan');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Chưa tìm được'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);

      repo.lookupStatus = 200;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('drug-candidate-0')), findsOneWidget);
      expect(find.text('Losartan 50mg'), findsWidgets);
    });
  });
}
