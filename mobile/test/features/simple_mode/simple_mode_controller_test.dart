import 'package:drugtime_mobile/core/storage/local_db/local_medication_store.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/simple_mode/data/simple_mode_store.dart';
import 'package:drugtime_mobile/features/simple_mode/domain/simple_mode_link.dart';
import 'package:drugtime_mobile/features/simple_mode/domain/simple_mode_next_dose.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocalStore implements LocalMedicationStore {
  _FakeLocalStore({this.schedules = const [], this.logged = const {}});

  final List<LocalMedicationSchedule> schedules;
  final Set<String> logged;

  @override
  Future<List<LocalMedicationSchedule>> getActiveSchedules({
    String? patientId,
  }) async =>
      schedules
          .where((s) =>
              (patientId == null || s.patientUserId == patientId) &&
              s.reminderEnabled)
          .toList();

  @override
  Future<bool> hasDoseLog({
    required int medicationScheduleId,
    required DateTime scheduledAt,
  }) async =>
      logged.contains(
        '$medicationScheduleId:${scheduledAt.toUtc().toIso8601String()}',
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalMedicationSchedule _schedule({
  required int id,
  required String name,
  String intakeTime = '08:00:00',
  String quantity = '2',
  String? strength = '500mg',
  String patientId = 'p1',
  bool reminderEnabled = true,
}) =>
    LocalMedicationSchedule(
      id: id,
      patientUserId: patientId,
      userMedicationId: id * 10,
      medicationId: id * 100,
      medicationName: name,
      strengthText: strength,
      dosageForm: 'Viên nén',
      quantityPerDose: quantity,
      dosesPerDay: 1,
      intakeTime: intakeTime,
      daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
      reminderEnabled: reminderEnabled,
      effectiveFrom: DateTime.utc(2026, 1, 1),
      serverSyncedAt: DateTime.utc(2026, 1, 1),
    );

HistoryDose _dose({
  required int scheduleId,
  required String name,
  required DateTime scheduledAt,
  HistoryDoseStatus status = HistoryDoseStatus.pending,
  int medicationId = 100,
}) =>
    HistoryDose(
      medicationId: medicationId,
      medicationName: name,
      scheduleId: scheduleId,
      scheduledAt: scheduledAt,
      takenAt: null,
      status: status,
      statusSource: 'test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SharedPreferencesSimpleModeStore (TC-SM-01, TC-SM-02)', () {
    test('TC-SM-01: defaults to false and persists true/false across instances',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store1 = SharedPreferencesSimpleModeStore();
      expect(await store1.readEnabled(), isFalse);

      await store1.writeEnabled(true);
      final store2 = SharedPreferencesSimpleModeStore();
      expect(await store2.readEnabled(), isTrue);

      await store2.writeEnabled(false);
      final store3 = SharedPreferencesSimpleModeStore();
      expect(await store3.readEnabled(), isFalse);
    });

    test('TC-SM-02: corrupt non-bool preference safely falls back to false',
        () async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesSimpleModeStore.storageKey: 'not-a-bool',
      });
      final store = SharedPreferencesSimpleModeStore();
      expect(await store.readEnabled(), isFalse);
    });
  });

  group('SimpleModeController (TC-SM-03)', () {
    test('TC-SM-03: load, setEnabled, toggle notify listeners and persist',
        () async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesSimpleModeStore.storageKey: true,
      });
      final store = SharedPreferencesSimpleModeStore();
      final controller = SimpleModeController(store: store);
      addTearDown(controller.dispose);

      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.enabled, isTrue);
      expect(notifications, 1);

      await controller.setEnabled(true);
      expect(notifications, 1);

      await controller.toggle();
      expect(controller.enabled, isFalse);
      expect(notifications, 2);
      expect(await store.readEnabled(), isFalse);

      await controller.setEnabled(true);
      expect(controller.enabled, isTrue);
      expect(notifications, 3);
      expect(await store.readEnabled(), isTrue);
    });
  });

  group('SimpleModeLink.parse (TC-SM-04)', () {
    test('TC-SM-04: parses simple-mode and reminder URIs and rejects invalid',
        () {
      expect(
        SimpleModeLink.parse(Uri.parse('drugtime://simple-mode')),
        isA<SimpleModeHomeLink>(),
      );

      final reminder = SimpleModeLink.parse(
        Uri.parse(
          'drugtime://reminder?schedule_id=12&scheduled_at=2026-11-30T01:00:00.000Z',
        ),
      );
      expect(reminder, isA<SimpleModeReminderLink>());
      final parsedReminder = reminder! as SimpleModeReminderLink;
      expect(parsedReminder.scheduleId, 12);
      expect(
        parsedReminder.scheduledAt,
        DateTime.utc(2026, 11, 30, 1, 0),
      );

      expect(SimpleModeLink.parse(null), isNull);
      expect(
          SimpleModeLink.parse(Uri.parse('https://example.com/link')), isNull);
      expect(
          SimpleModeLink.parse(Uri.parse('drugtime://meal?meal=toi')), isNull);
      expect(
        SimpleModeLink.parse(
          Uri.parse(
              'drugtime://reminder?schedule_id=abc&scheduled_at=2026-11-30T01:00:00.000Z'),
        ),
        isNull,
      );
      expect(
        SimpleModeLink.parse(
          Uri.parse(
              'drugtime://reminder?schedule_id=12&scheduled_at=2026-11-30T08:00:00'),
        ),
        isNull,
      );
    });
  });

  group('SimpleModeNextDoseSelector & OfflineLoader (TC-SM-05, TC-SM-06)', () {
    test('TC-SM-05: selects earliest confirmable/upcoming dose & dosage text',
        () {
      final now = DateTime.utc(2026, 11, 30, 1, 0); // 08:00 VN
      final doses = [
        _dose(
          scheduleId: 1,
          name: 'Amlodipine',
          scheduledAt: DateTime.utc(2026, 11, 30, 0, 0), // 07:00 VN
          status: HistoryDoseStatus.taken,
        ),
        _dose(
          scheduleId: 2,
          name: 'Metformin',
          scheduledAt:
              DateTime.utc(2026, 11, 30, 1, 10), // 08:10 VN (confirmable)
          medicationId: 200,
        ),
        _dose(
          scheduleId: 3,
          name: 'Losartan',
          scheduledAt: DateTime.utc(2026, 11, 30, 13, 0), // 20:00 VN
        ),
      ];

      final schedule = _schedule(
        id: 2,
        name: 'Metformin',
        quantity: '2',
        strength: '500mg',
      );

      final next = SimpleModeNextDoseSelector.selectNext(
        doses: doses,
        now: now,
        scheduleOf: (id) => id == 2 ? schedule : null,
      );

      expect(next, isNotNull);
      expect(next!.dose.scheduleId, 2);
      expect(next.canConfirm, isTrue);
      expect(next.dosageText, '2');

      const med = Medication(
        id: '3',
        catalogId: '300',
        name: 'Losartan',
        activeIngredient: 'Losartan',
        strength: '50mg',
        unit: 'viên',
        dosePerIntake: 0.5,
        frequency: DoseFrequency.once,
        timing: IntakeTiming.afterMeal,
      );
      expect(
        SimpleModeNextDoseSelector.formatDosageText(medication: med),
        '0.5 viên',
      );
      expect(
          SimpleModeNextDoseSelector.formatDosageText(), 'Chưa có liều lượng');
      for (final (timing, expected) in [
        (IntakeTiming.beforeMeal, 'Trước ăn'),
        (IntakeTiming.afterMeal, 'Sau ăn'),
        (IntakeTiming.anytime, 'Không phụ thuộc bữa ăn'),
      ]) {
        final card = SimpleModeNextDoseSelector.describe(
          next.dose,
          now: now,
          medication: med.copyWith(timing: timing),
          pendingSync: true,
        );
        expect(card.mealText, expected);
        expect(card.canConfirm, isFalse);
      }
      final unspecified = SimpleModeNextDoseSelector.describe(
        next.dose,
        now: now,
        medication: med.copyWith(hasIntakeTiming: false),
        pendingSync: false,
      );
      expect(unspecified.mealText, 'Chưa có hướng dẫn bữa ăn');
    });

    test('TC-SM-06: offline loader projects active schedules excluding logged',
        () async {
      // 07:45 VN on 2026-11-30 => 00:45 UTC
      final now = DateTime.utc(2026, 11, 30, 0, 45);
      final alreadyLoggedAt = DateTime.utc(2026, 11, 30, 0, 0); // 07:00 VN
      final store = _FakeLocalStore(
        schedules: [
          _schedule(id: 1, name: 'Vitamin C', intakeTime: '07:00:00'),
          _schedule(id: 2, name: 'Losartan 50mg', intakeTime: '08:00:00'),
          _schedule(
            id: 3,
            name: 'Disabled Med',
            intakeTime: '08:00:00',
            reminderEnabled: false,
          ),
        ],
        logged: {'1:${alreadyLoggedAt.toUtc().toIso8601String()}'},
      );

      final pending = await SimpleModeOfflineDoseLoader.loadTodayPending(
        store: store,
        patientId: 'p1',
        now: now,
      );

      expect(pending, hasLength(1));
      expect(pending.single.scheduleId, 2);
      expect(pending.single.medicationName, 'Losartan 50mg');
      expect(pending.single.scheduledAt, DateTime.utc(2026, 11, 30, 1, 0));
    });
  });

  test('TC-SM-24: SimpleModeController default store loads and toggles',
      () async {
    final controller = SimpleModeController();
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.loaded, isTrue);
    expect(controller.enabled, isFalse);
    await controller.setEnabled(true);
    expect(controller.enabled, isTrue);
  });
}
