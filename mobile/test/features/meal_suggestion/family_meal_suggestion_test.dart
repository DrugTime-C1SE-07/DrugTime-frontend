import 'dart:convert';
import 'dart:typed_data';

import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/features/meal_suggestion/data/meal_choice_store.dart';
import 'package:drugtime_mobile/features/meal_suggestion/data/meal_widget_bridge.dart';
import 'package:drugtime_mobile/features/meal_suggestion/data/repositories/family_meal_suggestion_repository.dart';
import 'package:drugtime_mobile/features/meal_suggestion/domain/entities/allergy_profile.dart';
import 'package:drugtime_mobile/features/meal_suggestion/domain/entities/meal_suggestion.dart';
import 'package:drugtime_mobile/features/meal_suggestion/domain/repositories/allergy_profile_repository.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/screens/meal_suggestion_screen.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/dietary_session.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/meal_choice_controller.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/meal_plan_controller.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/meal_plan_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'meal_test_helpers.dart';

void main() {
  test('TC-03: DietarySession.isolated is separate from DietarySession.instance',
      () {
    DietarySession.instance
      ..clear()
      ..restrictions = const DietaryDeclaration.items(['Ít muối'])
      ..preferences = const ['Chay'];
    final isolated = DietarySession.isolated();
    expect(isolated.isDeclared, isFalse);
    isolated.restrictions = const DietaryDeclaration.none();
    expect(DietarySession.instance.restrictions!.items, ['Ít muối']);
  });

  test('TC-05: MealChoiceController readOnly never mutates choices or widget',
      () async {
    final store = MemoryMealChoiceStore();
    final bridge = RecordingWidgetBridge();
    final c = MealChoiceController(store: store, bridge: bridge, readOnly: true);
    await c.bind('mother');
    await c.choose(
      MealType.trua,
      const MealChoice(name: 'Phở', kcal: 400, suggestionId: 1, dishIndex: 0),
    );
    expect(c.hasAny, isFalse);
    expect(bridge.published, isEmpty);
  });

  test(
      'TC-06 & TC-07 & TC-UNMOCK-08: FamilyMealSuggestionRepository forwards to remote & enforces pre-guard',
      () async {
    MealFailureKind? nextError;
    final remote = FakeMealRepository();
    final repo = FamilyMealSuggestionRepository(
      remote: remote,
      accessCheck: (patientId) => nextError,
    );
    final res = await repo.suggest(
      patientId: 'mother',
      mealType: MealType.trua,
      allergies: const DietaryDeclaration.none(),
      restrictions: const DietaryDeclaration.none(),
    );
    expect(res.disclaimer.trim(), isNotEmpty);
    expect(res.dishes, isNotEmpty);
    expect(remote.calls, hasLength(1));

    nextError = MealFailureKind.consentRevoked;
    await expectLater(
      repo.suggest(
        patientId: 'mother',
        mealType: MealType.trua,
        allergies: const DietaryDeclaration.none(),
        restrictions: const DietaryDeclaration.none(),
      ),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.consentRevoked)),
    );

    nextError = MealFailureKind.forbidden;
    await expectLater(
      repo.suggest(
        patientId: 'mother',
        mealType: MealType.trua,
        allergies: const DietaryDeclaration.none(),
        restrictions: const DietaryDeclaration.none(),
      ),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.forbidden)),
    );
    expect(remote.calls, hasLength(1));
  });

  test(
      'TC-08 & TC-UNMOCK-08: FamilyMealSuggestionRepository.fromApi calls POST /patients/{id}/meal-suggestions & maps 403',
      () async {
    final requests = <http.Request>[];
    var status = 200;
    var detail = 'ok';
    final api = ApiClient(
      baseUrl: Uri.parse('https://api.example'),
      httpClient: MockClient((req) async {
        requests.add(req);
        if (status != 200) {
          return http.Response(jsonEncode({'detail': detail}), status);
        }
        return http.Response(
          jsonEncode({
            'suggestion_id': 0,
            'meal_type': 'sang',
            'suggestions': [
              {
                'name': 'Phở gà',
                'dish_type': 'mon_nuoc',
                'is_new': true,
                'tags': ['Ít muối'],
                'kcal_estimate': 390,
                'cook_minutes': 20,
                'image': null,
                'benefits': [
                  {
                    'text': 'Nhẹ bụng',
                    'related_to': {'type': 'general', 'label': null},
                  }
                ],
                'ingredients': [],
              }
            ],
            'food_check': {'status': 'da_kiem_tra_khong_thay', 'warnings': []},
            'disclaimer': kDefaultMealDisclaimer,
            'refreshes_remaining': 0,
            'created_at': '2026-11-19T08:00:00+07:00',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final repo = FamilyMealSuggestionRepository.fromApi(api);
    final res = await repo.suggest(
      patientId: 'mother',
      mealType: MealType.sang,
      allergies: const DietaryDeclaration.none(),
      restrictions: const DietaryDeclaration.none(),
    );
    expect(requests.single.url.path, '/patients/mother/meal-suggestions');
    expect(res.suggestionId, 0);
    expect(res.refreshesRemaining, 0);
    expect(res.dishes.single.name, 'Phở gà');

    status = 403;
    detail = 'khong_co_quyen';
    await expectLater(
      repo.suggest(
        patientId: 'mother',
        mealType: MealType.sang,
        allergies: const DietaryDeclaration.none(),
        restrictions: const DietaryDeclaration.none(),
      ),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.forbidden)),
    );
  });

  testWidgets(
      'TC-09..TC-13: caregiverMode is read-only, displays disclaimer, clears & shows R8 on 403 retry',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final repo = FakeMealRepository()..uniqueIds = true;
    // sang fails transiently so user can tap retry later, trua & toi succeed.
    repo.responses.addAll([
      const MealSuggestionFailure(MealFailureKind.llmUnavailable),
      result(id: 0, type: MealType.trua, refreshesRemaining: 0),
      result(id: 0, type: MealType.toi, refreshesRemaining: 0),
    ]);
    final session = DietarySession.isolated()
      ..restrictions = const DietaryDeclaration.none();
    final plan = MealPlanController(
      repository: repo,
      allergyRepository: FakeAllergyRepository(reportedAllergy),
      session: session,
      now: () => DateTime.utc(2026, 11, 16, 4, 30),
    );
    final choices = MealChoiceController(
      store: MemoryMealChoiceStore(),
      readOnly: true,
    );
    final deniedCalls = <MealFailureKind>[];
    await tester.pumpWidget(
      MealPlanScope(
        plan: plan,
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onAccessDenied: (f) => deniedCalls.add(f.kind),
            onDeclareAllergy: (_) async =>
                throw StateError('QD-27 must not declare allergy'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(find.textContaining('cho Mẹ Hoa'), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);
    expect(find.byKey(const ValueKey('choose-0')), findsNothing);
    expect(find.byKey(const ValueKey('detail-0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('detail-choose')), findsNothing);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();

    // Switch to failed Sáng tab and tap Retry when server returns 403 forbidden.
    await tester.tap(find.text('Sáng'));
    await tester.pumpAndSettle();
    repo.responses.add(const MealSuggestionFailure(MealFailureKind.forbidden));
    final retryFinder = find.byKey(const ValueKey('retry'));
    expect(retryFinder, findsOneWidget);
    await tester.tap(retryFinder);
    await tester.pumpAndSettle();
    expect(plan.hasMenu, isFalse);
    expect(deniedCalls, [MealFailureKind.forbidden]);
    expect(find.byKey(const ValueKey('meal-denied-view')), findsOneWidget);
    expect(find.byKey(const ValueKey('retry')), findsNothing);
  });

  testWidgets('TC-16: patient unreported allergy in caregiverMode blocks API read-only',
      (tester) async {
    final repo = FakeMealRepository()..uniqueIds = true;
    final session = DietarySession.isolated()
      ..restrictions = const DietaryDeclaration.none();
    final plan = MealPlanController(
      repository: repo,
      allergyRepository: FakeAllergyRepository(const AllergyProfile.unreported()),
      session: session,
      now: () => DateTime.utc(2026, 11, 16, 4, 30),
    );
    final choices = MealChoiceController(
      store: MemoryMealChoiceStore(),
      readOnly: true,
    );
    await tester.pumpWidget(
      MealPlanScope(
        plan: plan,
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onDeclareAllergy: (_) async =>
                throw StateError('QD-27 must not declare allergy'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.byKey(const ValueKey('declare-allergy')), findsNothing);
    expect(find.byKey(const ValueKey('fm-meal-unreported-allergy')),
        findsOneWidget);
  });

  testWidgets(
      'TC-13: 403 consentRevoked clears memory and re-checks live on reopen without cached permission',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final repo = FakeMealRepository()..uniqueIds = true;
    repo.responses.addAll([
      const MealSuggestionFailure(MealFailureKind.consentRevoked),
      const MealSuggestionFailure(MealFailureKind.consentRevoked),
      const MealSuggestionFailure(MealFailureKind.consentRevoked),
    ]);
    MealPlanController makePlan() => MealPlanController(
          repository: repo,
          allergyRepository: FakeAllergyRepository(reportedAllergy),
          session: DietarySession.isolated(),
          now: () => DateTime.utc(2026, 11, 16, 4, 30),
        );
    final deniedCalls = <MealFailureKind>[];
    final choices = MealChoiceController(
        store: MemoryMealChoiceStore(), readOnly: true);

    await tester.pumpWidget(
      MealPlanScope(
        plan: makePlan(),
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            key: const ValueKey('open-1'),
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onAccessDenied: (f) => deniedCalls.add(f.kind),
            onDeclareAllergy: (_) async => false,
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(deniedCalls, [MealFailureKind.consentRevoked]);
    expect(find.byKey(const ValueKey('meal-denied-view')), findsOneWidget);
    expect(find.byKey(const ValueKey('retry')), findsNothing);
    final callsAfterRevoke = repo.calls.length;

    // Reopen fresh (permission restored on server -> fresh live call succeeds, CD4 no cache)
    await tester.pumpWidget(
      MealPlanScope(
        plan: makePlan(),
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            key: const ValueKey('open-2'),
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onDeclareAllergy: (_) async => false,
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(repo.calls.length, greaterThan(callsAfterRevoke));
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);
  });

  test(
      'TC-17 & TC-UNMOCK-07/08: FamilyMealSuggestionRepository image forwarding and FamilyAllergyProfileRepository HTTP/error mapping',
      () async {
    final remote = FakeMealRepository();
    final withRemote = FamilyMealSuggestionRepository(remote: remote);
    expect(await withRemote.imageStates([9]), isEmpty);
    expect(remote.imageCalls, [
      [9]
    ]);
    await expectLater(
      withRemote.imageBytes(const MealDishImage(
          imageId: 9, status: MealImageStatus.ready, url: '/meal-images/9')),
      completes,
    );

    final requests = <http.Request>[];
    var status = 200;
    Object body = {
      'revision': 'v1',
      'allergies': {'status': 'none_known'},
      'conditions': {'status': 'none_known'},
      'physiological_states': {'status': 'none_known'},
    };
    final api = ApiClient(
      baseUrl: Uri.parse('https://api.example'),
      httpClient: MockClient((req) async {
        requests.add(req);
        if (req.url.path == '/patients/net-err/health-setup') {
          throw http.ClientException('offline');
        }
        return http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );

    MealFailureKind? allergyDenied = MealFailureKind.forbidden;
    final allergyRepo = FamilyAllergyProfileRepository(
      api: api,
      patientId: 'mother',
      accessCheck: (_) => allergyDenied,
    );
    await expectLater(
      allergyRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.forbidden)),
    );
    expect(requests, isEmpty);

    allergyDenied = null;
    expect((await allergyRepo.load()).status, AllergyStatus.noneKnown);
    expect(requests.single.url.path, '/patients/mother/health-setup');

    status = 403;
    body = {'detail': 'khong_co_quyen'};
    await expectLater(
      allergyRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.forbidden)),
    );

    body = {'detail': 'consent_revoked'};
    await expectLater(
      allergyRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.consentRevoked)),
    );

    body = {'detail': 'account_pending_deletion'};
    await expectLater(
      allergyRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.forbidden)),
    );

    status = 500;
    body = {'detail': 'internal'};
    await expectLater(
      allergyRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.unknown)),
    );

    final netRepo = FamilyAllergyProfileRepository(
      api: api,
      patientId: 'net-err',
    );
    await expectLater(
      netRepo.load(),
      throwsA(predicate<MealSuggestionFailure>(
          (e) => e.kind == MealFailureKind.network)),
    );
  });

  test(
      'TC-18: MealChoiceController readOnly guards attachThumbnail, unchoose, clear, signOut',
      () async {
    final store = MemoryMealChoiceStore();
    final bridge = RecordingWidgetBridge();
    final c = MealChoiceController(store: store, bridge: bridge, readOnly: true);
    await c.bind('mother');
    await c.bind('mother'); // same id _rollDay branch
    const choice = MealChoice(
        name: 'Cháo', kcal: 300, suggestionId: 1, dishIndex: 0, imageId: 1);
    await c.attachThumbnail(
        MealType.sang, choice, Uint8List.fromList([1, 2, 3]));
    await c.unchoose(MealType.sang);
    await c.clear();
    await c.signOut();
    expect(c.hasAny, isFalse);
    expect(bridge.published, isEmpty);
    expect(bridge.thumbnails, isEmpty);
    c.dispose();
  });

  test('TC-19: validateDietaryItems covers limits, blanks, duplicates', () {
    expect(validateDietaryItems(['a', 'b'], max: 1), isNotNull);
    expect(validateDietaryItems(['  '], max: 5), isNotNull);
    expect(validateDietaryItems(['a' * 41], max: 5), isNotNull);
    expect(validateDietaryItems(['Tôm', 'tôm'], max: 5), isNotNull);
    expect(validateDietaryItems(['Ít muối', 'Ít đường'], max: 5), isNull);
  });

  test(
      'TC-20: MealChoiceController bind(null), publish, attachThumbnail match & mismatch',
      () async {
    final store = MemoryMealChoiceStore();
    final bridge = RecordingWidgetBridge();
    final c = MealChoiceController(store: store, bridge: bridge);
    await c.bind('u1');
    const c1 = MealChoice(name: 'Cháo', kcal: 300, suggestionId: 1, dishIndex: 0);
    const c2 = MealChoice(name: 'Phở', kcal: 400, suggestionId: 2, dishIndex: 1);
    await c.choose(MealType.sang, c1);
    final png = Uint8List.fromList([1, 2, 3]);
    await c.attachThumbnail(MealType.sang, c2, png); // mismatch ignored
    expect(bridge.thumbnails[MealType.sang], isNull);
    await c.attachThumbnail(MealType.sang, c1, png); // match saved
    expect(bridge.thumbnails[MealType.sang], png);
    await c.unchoose(MealType.toi); // absent no-op
    await c.publish();
    await c.bind(null);
    expect(bridge.published.last.state, TodayMenuState.signedOut);
    c.dispose();
  });

  testWidgets(
      'TC-UNMOCK-03: stateless caregiverMode (suggestionId=0, refreshesRemaining=0) hides refresh UI and avoids Hero collisions across tabs',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repo = FakeMealRepository();
    for (final m in MealType.values) {
      repo.responses.add(result(
        id: 0,
        type: m,
        refreshesRemaining: 0,
        dishes: [dish('Món ${m.tabLabel} 0')],
      ));
    }
    final plan = MealPlanController(
      repository: repo,
      allergyRepository: FakeAllergyRepository(reportedAllergy),
      session: DietarySession.isolated(),
      now: () => DateTime.utc(2026, 11, 16, 4, 30),
    );
    final choices =
        MealChoiceController(store: MemoryMealChoiceStore(), readOnly: true);

    await tester.pumpWidget(
      MealPlanScope(
        plan: plan,
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onDeclareAllergy: (_) async => false,
          ),
        ),
      ),
    );
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    expect(find.byKey(const ValueKey('refresh')), findsNothing);
    expect(find.byKey(const ValueKey('refresh-remaining')), findsNothing);

    // Switch tab Trưa -> Sáng and push detail mid-transition with suggestionId=0
    await tester.tap(find.text('Sáng'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.tap(find.byKey(const ValueKey('detail-0')).last);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('detail-image-frame')), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-disclaimer')), findsOneWidget);
  });

  testWidgets(
      'TC-UNMOCK-04: caregiverMode shows retryable error (not unreported) on non-403 health-setup failure (FormatException & network) and recovers on retry',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final repo = FakeMealRepository();
    final allergyRepo = _FlakyAllergyRepository([
      const FormatException('invalid health-setup json'),
      const MealSuggestionFailure(MealFailureKind.network),
      reportedAllergy,
    ]);
    final plan = MealPlanController(
      repository: repo,
      allergyRepository: allergyRepo,
      session: DietarySession.isolated(),
      now: () => DateTime.utc(2026, 11, 16, 4, 30),
    );
    final choices =
        MealChoiceController(store: MemoryMealChoiceStore(), readOnly: true);

    await tester.pumpWidget(
      MealPlanScope(
        plan: plan,
        choices: choices,
        child: MaterialApp(
          home: MealSuggestionScreen(
            patientId: 'mother',
            patientName: 'Mẹ Hoa',
            caregiverMode: true,
            onDeclareAllergy: (_) async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // First failure: FormatException leaves plan.allergyFailure == null while allergyFailed == true
    expect(plan.allergyFailed, isTrue);
    expect(plan.allergyFailure, isNull);
    expect(find.byKey(const ValueKey('fm-meal-unreported-allergy')),
        findsNothing);
    expect(find.byKey(const ValueKey('fm-meal-allergy-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('fm-meal-allergy-retry')), findsOneWidget);
    expect(repo.calls, isEmpty);

    // Retry -> second failure: MealSuggestionFailure(network)
    await tester.tap(find.byKey(const ValueKey('fm-meal-allergy-retry')));
    await tester.pumpAndSettle();
    expect(plan.allergyFailure?.kind, MealFailureKind.network);
    expect(find.byKey(const ValueKey('fm-meal-unreported-allergy')),
        findsNothing);
    expect(find.byKey(const ValueKey('fm-meal-allergy-error')), findsOneWidget);
    expect(repo.calls, isEmpty);

    // Retry -> recovers to meal suggestions
    await tester.tap(find.byKey(const ValueKey('fm-meal-allergy-retry')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(repo.calls, hasLength(3));
  });

  testWidgets(
      'TC-UNMOCK-11: caregiverMode re-checks GET /health-setup on reopen after 200 unreported',
      (tester) async {
    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final repo = FakeMealRepository();
    final allergyRepo = _FlakyAllergyRepository([
      const AllergyProfile.unreported(),
      reportedAllergy,
    ]);
    final plan = MealPlanController(
      repository: repo,
      allergyRepository: allergyRepo,
      now: () => DateTime(2026, 4, 15, 11, 30),
    );
    addTearDown(plan.dispose);
    final choices =
        MealChoiceController(store: MemoryMealChoiceStore(), readOnly: true);

    Widget buildScreen() => MealPlanScope(
          plan: plan,
          choices: choices,
          child: MaterialApp(
            home: MealSuggestionScreen(
              patientId: 'mother',
              patientName: 'Mẹ Hoa',
              caregiverMode: true,
              onDeclareAllergy: (_) async => false,
            ),
          ),
        );

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fm-meal-unreported-allergy')),
        findsOneWidget);
    expect(repo.calls, isEmpty);

    // Simulate closing and reopening MealSuggestionScreen with the same plan.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildScreen());
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fm-meal-readonly-chip')), findsOneWidget);
    expect(repo.calls, hasLength(3));
  });
}

class _FlakyAllergyRepository implements AllergyProfileRepository {
  _FlakyAllergyRepository(this._queue);
  final List<Object> _queue;

  @override
  Future<AllergyProfile> load() async {
    final next = _queue.removeAt(0);
    if (next is Exception) throw next;
    return next as AllergyProfile;
  }
}
