import 'dart:async';
import 'dart:convert';

import 'package:drugtime_mobile/app/theme/app_theme.dart';
import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_caregiver_repository.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_family_link_repository.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/family_link_scope.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/invite_link_controller.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/linked_patients_controller.dart';
import 'package:drugtime_mobile/features/meal_suggestion/domain/entities/meal_suggestion.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/analyzing/analyzing_view.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/screens/meal_detail_screens.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/dietary_session.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/meal_plan_controller.dart';
import 'package:drugtime_mobile/features/patient_monitor/presentation/patient_monitor_controller.dart';
import 'package:drugtime_mobile/features/patient_monitor/presentation/patient_monitor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../meal_suggestion/meal_test_helpers.dart';
import 'patient_monitor_screen_test.dart';

class _TwoPatientRepo extends ScreenRepo {
  _TwoPatientRepo() : super(day: Day.ok);

  @override
  Future<List<LinkedPatient>> patients() async => const [
        LinkedPatient(id: 'mother', name: 'Mẹ Hoa'),
        LinkedPatient(id: 'father', name: 'Bố Bình'),
      ];
}

class _TwoPatientMealRepo extends FakeMealRepository {
  @override
  Future<MealSuggestionResult> suggest({
    required String patientId,
    required MealType mealType,
    required DietaryDeclaration allergies,
    required DietaryDeclaration restrictions,
    List<String> preferences = const [],
    int? previousSuggestionId,
  }) async {
    await super.suggest(
      patientId: patientId,
      mealType: mealType,
      allergies: allergies,
      restrictions: restrictions,
      preferences: preferences,
      previousSuggestionId: previousSuggestionId,
    );
    return result(
      id: 7000 + calls.length,
      type: mealType,
      dishes: [dish('Món của $patientId ${calls.length}')],
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  await tester.pumpAndSettle();
}

class _RevocableRepo extends ScreenRepo {
  _RevocableRepo() : super(day: Day.ok);
  bool revoked = false;

  @override
  Future<List<LinkedPatient>> patients() async =>
      revoked ? const [] : await super.patients();
}

const _chip = ValueKey('fm-meal-readonly-chip');
const _disclaimer = ValueKey('meal-disclaimer');

void main() {
  testWidgets(
      'TC-01, TC-14: PatientMonitorScreen launches meal UI for patient and clears on revoke',
      (tester) async {
    final controller = await pumpMonitor(tester, ScreenRepo(day: Day.ok));
    expect(find.byKey(const Key('open-meal-suggestion')), findsOneWidget);
    expect(find.text('Gợi ý bữa ăn'), findsOneWidget);

    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(find.text('Mẹ Hoa · chỉ xem'), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);

    // TC-14: revoke while MealSuggestionScreen is open transitions immediately to R8
    controller.revoke('mother');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('monitor-lost')), findsOneWidget);
  });

  testWidgets(
      'TC-02: switching patient-a to patient-b in PatientMonitorScreen isolates meal cache',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final repo = _TwoPatientRepo();
    final controller = PatientMonitorController(repo, clock: () => screenNow);
    final invites = InviteLinkController();
    addTearDown(controller.dispose);
    addTearDown(invites.dispose);
    controller.setSession('Nam', available: true);
    await controller.loadHub();
    await controller.select('mother');

    final seenPatientIds = <String>[];
    final mealRepo = _TwoPatientMealRepo()..uniqueIds = true;
    Widget buildFor(String pid) => FamilyLinkScope(
          repository: InMemoryFamilyLinkRepository(),
          caregivers: InMemoryCaregiverRepository(),
          invites: invites,
          monitor: controller,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: PatientMonitorScreen(
              patientId: pid,
              mealRepositoryBuilder: (c) {
                seenPatientIds.add(c.patientId ?? '');
                return mealRepo;
              },
              mealAllergyRepositoryBuilder: (_) =>
                  FakeAllergyRepository(reportedAllergy),
            ),
          ),
        );

    await tester.pumpWidget(buildFor('mother'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.text('Mẹ Hoa · chỉ xem'), findsOneWidget);
    final motherDish =
        tester.widget<Text>(find.byKey(const ValueKey('dish-name-0'))).data;
    final callsAfterMother = mealRepo.calls.length;

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();

    // Switch monitor to father
    await controller.select('father');
    await tester.pumpWidget(buildFor('father'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(seenPatientIds, ['mother', 'father']);
    expect(mealRepo.calls.length, greaterThan(callsAfterMother));
    expect(find.text('Bố Bình · chỉ xem'), findsOneWidget);
    expect(find.text('Mẹ Hoa · chỉ xem'), findsNothing);
    final fatherDish =
        tester.widget<Text>(find.byKey(const ValueKey('dish-name-0'))).data;
    expect(fatherDish, isNot(motherDish));
  });

  test(
      'TC-04: MealPlanController.bind switches user and isolates DietarySession',
      () async {
    final repo = FakeMealRepository();
    final session = DietarySession.instance
      ..clear()
      ..restrictions = const DietaryDeclaration.none()
      ..preferences = const ['Ít cay'];
    final c = MealPlanController(
      repository: repo,
      allergyRepository: FakeAllergyRepository(reportedAllergy),
      session: session,
      now: () => DateTime.utc(2026, 11, 16, 4, 30),
    )..bind('patient-a');
    await c.loadAllergy();
    await c.analyze();
    expect(c.hasMenu, isTrue);

    c.bind('patient-b');
    expect(c.hasMenu, isFalse);
    expect(c.allergy, isNull);
    expect(c.dietaryDeclared, isFalse);
    c.dispose();
  });

  testWidgets(
      'TC-UNMOCK-01: PatientMonitorScreen default wiring calls GET /patients/{id}/health-setup and POST /patients/{id}/meal-suggestions',
      (tester) async {
    final requests = <http.Request>[];
    final repo = _HttpMealRepo(
      onRequest: (req) async {
        requests.add(req);
        if (req.method == 'GET' &&
            req.url.path == '/patients/mother/health-setup') {
          return http.Response(
            jsonEncode({
              'revision': 'v1',
              'allergies': {
                'status': 'reported',
                'catalog_ids': ['shrimp'],
                'catalog_items': [
                  {'id': 'shrimp', 'category': 'food', 'name': 'Tôm'}
                ],
                'custom_names': <String>[],
              },
              'conditions': {'status': 'none_known'},
              'physiological_states': {'status': 'none_known'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.method == 'POST' &&
            req.url.path == '/patients/mother/meal-suggestions') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'suggestion_id': 0,
              'meal_type': body['meal_type'],
              'suggestions': [
                {
                  'name': 'Cơm cá hồi thật',
                  'dish_type': 'com',
                  'is_new': true,
                  'tags': ['Ít muối'],
                  'kcal_estimate': 430,
                  'cook_minutes': 20,
                  'image': null,
                  'benefits': [
                    {
                      'text': 'Không có tôm',
                      'related_to': {'type': 'allergy', 'label': 'Tôm'},
                    }
                  ],
                  'ingredients': [
                    {
                      'name': 'Cá hồi',
                      'amount': '120 g',
                      'group': 'chinh',
                      'use_sparingly': false,
                    }
                  ],
                }
              ],
              'food_check': {
                'status': 'da_kiem_tra_khong_thay',
                'warnings': []
              },
              'disclaimer': disclaimer,
              'refreshes_remaining': 0,
              'created_at': '2026-11-19T09:00:00+07:00',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'detail': 'not_found'}), 404);
      },
    );

    await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();

    final hsCalls =
        requests.where((r) => r.url.path == '/patients/mother/health-setup');
    final mealCalls = requests
        .where((r) => r.url.path == '/patients/mother/meal-suggestions');
    expect(hsCalls, hasLength(1));
    expect(hsCalls.single.url.queryParameters, isEmpty);
    expect(mealCalls, hasLength(3));
    for (final call in mealCalls) {
      final body = jsonDecode(call.body) as Map<String, dynamic>;
      expect(body['allergies'], {
        'none': false,
        'items': ['Tôm'],
      });
      expect(body.containsKey('previous_suggestion_id'), isFalse);
    }
    expect(find.text('Cơm cá hồi thật'), findsOneWidget);
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);
  });

  testWidgets(
      'TC-UNMOCK-02: GET /patients/{id}/health-setup 403 khong_co_quyen blocks meal API and revokes to R8',
      (tester) async {
    final requests = <http.Request>[];
    final repo = _HttpMealRepo(
      onRequest: (req) async {
        requests.add(req);
        if (req.url.path == '/patients/mother/health-setup') {
          return http.Response(
            jsonEncode({'detail': 'khong_co_quyen'}),
            403,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'detail': 'unexpected'}), 500);
      },
    );

    final controller = await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();

    expect(requests.where((r) => r.url.path == '/patients/mother/health-setup'),
        hasLength(1));
    expect(
        requests
            .where((r) => r.url.path == '/patients/mother/meal-suggestions'),
        isEmpty);
    expect(controller.denied, isTrue);
    expect(find.byKey(const Key('monitor-lost')), findsOneWidget);
  });

  testWidgets(
      'TC-UNMOCK-06: 403 consent_revoked on meal-suggestions shows consent-denied without revoking PatientMonitorController and re-checks live on reopen',
      (tester) async {
    var allowMeal = false;
    final requests = <http.Request>[];
    final repo = _HttpMealRepo(
      onRequest: (req) async {
        requests.add(req);
        if (req.url.path == '/patients/mother/health-setup') {
          return http.Response(
            jsonEncode({
              'revision': 'v1',
              'allergies': {'status': 'none_known'},
              'conditions': {'status': 'none_known'},
              'physiological_states': {'status': 'none_known'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path == '/patients/mother/meal-suggestions') {
          if (!allowMeal) {
            return http.Response(
              jsonEncode({'detail': 'consent_revoked'}),
              403,
              headers: {'content-type': 'application/json'},
            );
          }
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'suggestion_id': 0,
              'meal_type': body['meal_type'],
              'suggestions': [
                {
                  'name': 'Cháo gà phục hồi',
                  'dish_type': 'chao_sup',
                  'is_new': true,
                  'tags': ['Dễ tiêu'],
                  'kcal_estimate': 350,
                  'cook_minutes': 20,
                  'image': null,
                  'benefits': [
                    {
                      'text': 'Dễ tiêu hóa',
                      'related_to': {'type': 'general', 'label': null},
                    }
                  ],
                  'ingredients': [],
                }
              ],
              'food_check': {
                'status': 'da_kiem_tra_khong_thay',
                'warnings': []
              },
              'disclaimer': disclaimer,
              'refreshes_remaining': 0,
              'created_at': '2026-11-19T09:00:00+07:00',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'detail': 'not_found'}), 404);
      },
    );

    final controller = await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();

    expect(controller.denied, isFalse);
    expect(find.byKey(const ValueKey('meal-denied-view')), findsOneWidget);
    expect(find.text('Mẹ Hoa chưa bật gợi ý bữa ăn'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lost-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-meal-suggestion')), findsOneWidget);

    allowMeal = true;
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.text('Cháo gà phục hồi'), findsOneWidget);
  });

  testWidgets(
      'TC-UNMOCK-05: GET /patients/{id}/health-setup unreported blocks meal API read-only (QD-27)',
      (tester) async {
    final requests = <http.Request>[];
    final repo = _HttpMealRepo(
      onRequest: (req) async {
        requests.add(req);
        if (req.method == 'GET' &&
            req.url.path == '/patients/mother/health-setup') {
          return http.Response(
            jsonEncode({
              'revision': 'v1',
              'allergies': {'status': 'unreported'},
              'conditions': {'status': 'none_known'},
              'physiological_states': {'status': 'none_known'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'detail': 'unexpected'}), 500);
      },
    );

    await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    await tester.pumpAndSettle();

    expect(requests.where((r) => r.url.path == '/patients/mother/health-setup'),
        hasLength(1));
    expect(
        requests
            .where((r) => r.url.path == '/patients/mother/meal-suggestions'),
        isEmpty);
    expect(find.byKey(const ValueKey('declare-allergy')), findsNothing);
    expect(find.byKey(const ValueKey('fm-meal-unreported-allergy')),
        findsOneWidget);
  });

  testWidgets(
      'TC-UNMOCK-09: switching mother to father on default PatientMonitorScreen HTTP wiring isolates requests and clears stale data',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final requests = <http.Request>[];
    final repo = _HttpMealRepo(
      customPatients: const [
        LinkedPatient(id: 'mother', name: 'Mẹ Hoa'),
        LinkedPatient(id: 'father', name: 'Bố Bình'),
      ],
      onRequest: (req) async {
        requests.add(req);
        if (req.method == 'GET' && req.url.path.endsWith('/health-setup')) {
          return http.Response(
            jsonEncode({
              'revision': 'v1',
              'allergies': {'status': 'none_known'},
              'conditions': {'status': 'none_known'},
              'physiological_states': {'status': 'none_known'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.method == 'POST' &&
            req.url.path.endsWith('/meal-suggestions')) {
          final isMother = req.url.path.contains('/mother/');
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'suggestion_id': 0,
              'meal_type': body['meal_type'],
              'suggestions': [
                {
                  'name': isMother ? 'Cháo của Mẹ' : 'Cơm của Bố',
                  'dish_type': 'com',
                  'is_new': true,
                  'tags': ['Ít muối'],
                  'kcal_estimate': 400,
                  'cook_minutes': 20,
                  'image': null,
                  'benefits': [
                    {
                      'text': 'Cân bằng dinh dưỡng',
                      'related_to': {'type': 'general', 'label': null},
                    }
                  ],
                  'ingredients': [],
                }
              ],
              'food_check': {
                'status': 'da_kiem_tra_khong_thay',
                'warnings': []
              },
              'disclaimer': disclaimer,
              'refreshes_remaining': 0,
              'created_at': '2026-11-19T09:00:00+07:00',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'detail': 'not_found'}), 404);
      },
    );

    final controller = PatientMonitorController(repo, clock: () => screenNow);
    final invites = InviteLinkController();
    addTearDown(controller.dispose);
    addTearDown(invites.dispose);
    controller.setSession('Nam', available: true);
    await controller.loadHub();
    await controller.select('mother');

    Widget buildFor(String pid) => FamilyLinkScope(
          repository: InMemoryFamilyLinkRepository(),
          caregivers: InMemoryCaregiverRepository(),
          invites: invites,
          monitor: controller,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: PatientMonitorScreen(patientId: pid),
          ),
        );

    await tester.pumpWidget(buildFor('mother'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.text('Mẹ Hoa · chỉ xem'), findsOneWidget);
    expect(find.text('Cháo của Mẹ'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();

    await controller.select('father');
    await tester.pumpWidget(buildFor('father'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();

    expect(requests.where((r) => r.url.path == '/patients/father/health-setup'),
        hasLength(1));
    expect(
        requests
            .where((r) => r.url.path == '/patients/father/meal-suggestions'),
        hasLength(3));
    expect(find.text('Bố Bình · chỉ xem'), findsOneWidget);
    expect(find.text('Mẹ Hoa · chỉ xem'), findsNothing);
    expect(find.text('Cơm của Bố'), findsOneWidget);
    expect(find.text('Cháo của Mẹ'), findsNothing);
  });

  testWidgets('T8: màn bữa ăn giữ qua lúc ra nền và đọc lại từ server (AC7)',
      (tester) async {
    final repo = ScreenRepo(day: Day.ok);
    final controller = await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    await _settle(tester);
    expect(find.byKey(_disclaimer), findsOneWidget);
    var calls = repo.mealCalls;

    controller.setSession('Nam', available: false);
    await _settle(tester);
    expect(find.text('Cần kết nối lại'), findsOneWidget);
    expect(find.byKey(_disclaimer), findsNothing);

    controller.setSession('Nam', available: true);
    await _settle(tester);
    expect(find.byKey(_chip), findsOneWidget);
    expect(find.byKey(_disclaimer), findsOneWidget);
    expect(repo.mealCalls, greaterThan(calls));

    // ra nền thật: không có khung hình nào giữa hai lần đổi trạng thái
    calls = repo.mealCalls;
    controller.setSession('Nam', available: false);
    controller.setSession('Nam', available: true);
    await _settle(tester);
    expect(find.byKey(_disclaimer), findsOneWidget);
    expect(repo.mealCalls, greaterThan(calls));
  });

  testWidgets(
      'T9: ra nền lúc màn phân tích đang mở không đóng màn bữa ăn (AC7)',
      (tester) async {
    final controller = await pumpMonitor(tester, ScreenRepo(day: Day.ok));
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(AnalyzingView), findsOneWidget);

    controller.setSession('Nam', available: false);
    await tester.pump();
    controller.setSession('Nam', available: true);
    await _settle(tester);

    expect(find.byType(AnalyzingView), findsNothing);
    expect(find.byKey(_chip), findsOneWidget);
    expect(find.byKey(_disclaimer), findsOneWidget);
    expect(controller.denied, isFalse);
  });

  testWidgets('T9b: ra nền lúc chi tiết món đang mở → về màn gợi ý (AC7)',
      (tester) async {
    final controller = await pumpMonitor(tester, ScreenRepo(day: Day.ok));
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('detail-0')));
    await _settle(tester);
    expect(find.byType(MealDetailScreen), findsOneWidget);

    controller.setSession('Nam', available: false);
    await tester.pump();
    controller.setSession('Nam', available: true);
    await _settle(tester);

    expect(find.byType(MealDetailScreen), findsNothing);
    expect(find.byKey(_chip), findsOneWidget);
    expect(controller.denied, isFalse);
  });

  testWidgets('T11: ra nền không đóng màn khác đang mở trên màn bữa ăn (AC7)',
      (tester) async {
    final controller = await pumpMonitor(tester, ScreenRepo(day: Day.ok));
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    await _settle(tester);
    final navigator =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    // như màn nhắc liều: app mở bằng route có tên
    unawaited(navigator.push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/dose-reminder'),
        builder: (_) => const Scaffold(body: Text('Nhắc liều')))));
    await _settle(tester);

    controller.setSession('Nam', available: false);
    await tester.pump();
    controller.setSession('Nam', available: true);
    await _settle(tester);

    expect(find.text('Nhắc liều'), findsOneWidget);
    navigator.pop();
    await _settle(tester);
    expect(find.byKey(_chip), findsOneWidget);
    expect(find.byKey(_disclaimer), findsOneWidget);
  });

  testWidgets(
      'T10: bị rút quyền lúc ở nền → đóng màn bữa ăn, hiện R8 (AC7, AC3)',
      (tester) async {
    final repo = _RevocableRepo();
    final controller = await pumpMonitor(tester, repo);
    await tester.tap(find.byKey(const Key('open-meal-suggestion')));
    await _settle(tester);

    controller.setSession('Nam', available: false);
    await _settle(tester);
    repo.revoked = true;
    controller.setSession('Nam', available: true);
    await _settle(tester);

    expect(find.byKey(const Key('monitor-lost')), findsOneWidget);
    expect(find.text('Không còn xem được'), findsOneWidget);
    expect(find.byKey(_chip), findsNothing);
  });
}

class _HttpMealRepo extends ScreenRepo {
  _HttpMealRepo({
    required Future<http.Response> Function(http.Request) onRequest,
    this.customPatients,
  })  : _httpApi = ApiClient(
          baseUrl: Uri.parse('https://test.invalid'),
          httpClient: MockClient(onRequest),
        ),
        super(day: Day.ok);

  final ApiClient _httpApi;
  final List<LinkedPatient>? customPatients;

  @override
  ApiClient get api => _httpApi;

  @override
  Future<List<LinkedPatient>> patients() async =>
      customPatients ?? await super.patients();
}
