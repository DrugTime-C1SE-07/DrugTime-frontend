import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_medication_store.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/reminder/data/pending_reminder_group.dart';
import 'package:flutter_test/flutter_test.dart';

LocalMedicationSchedule schedule(
  int id, {
  String time = '08:00',
  List<int> days = const [1, 2, 3, 4, 5, 6, 7],
  bool reminder = true,
  DateTime? from,
  DateTime? ended,
  String? strength = '500mg',
}) =>
    LocalMedicationSchedule(
      id: id,
      patientUserId: 'p1',
      userMedicationId: id,
      medicationId: id,
      medicationName: 'Thuốc $id',
      strengthText: strength,
      dosageForm: 'Sau ăn',
      quantityPerDose: '1',
      dosesPerDay: 1,
      intakeTime: time,
      daysOfWeek: days,
      reminderEnabled: reminder,
      effectiveFrom: from ?? DateTime.utc(2026, 1, 1),
      endedAt: ended,
      serverSyncedAt: DateTime.utc(2026, 1, 1),
    );

class _Store implements LocalMedicationStore {
  _Store(this.schedules, {this.recorded = const {}});
  final List<LocalMedicationSchedule> schedules;
  final Set<int> recorded;

  @override
  Future<LocalMedicationSchedule?> getScheduleById(int scheduleId) async {
    for (final s in schedules) {
      if (s.id == scheduleId) return s;
    }
    return null;
  }

  @override
  Future<List<LocalMedicationSchedule>> getActiveSchedules(
          {String? patientId}) async =>
      schedules;

  @override
  Future<bool> hasDoseLog({
    required int medicationScheduleId,
    required DateTime scheduledAt,
  }) async =>
      recorded.contains(medicationScheduleId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // 2026-12-03 (Thứ Năm) 08:00 giờ Việt Nam.
  final at = DateTime.utc(2026, 12, 3, 1);
  NotificationPayload payload(int id) =>
      NotificationPayload(medicationScheduleId: id, scheduledAt: at);

  test('groups every schedule at the same Vietnam time', () async {
    final result = await loadPendingReminderGroup(
      _Store([
        schedule(1),
        schedule(2),
        schedule(3, time: '09:00'),
        schedule(4, reminder: false),
        schedule(5, days: const [1]),
        schedule(6, from: DateTime.utc(2026, 12, 4)),
        schedule(7, ended: at),
      ]),
      payload(1),
    );

    final group = (result as PendingReminderFound).group;
    expect(group.items.map((i) => i.medicationScheduleId), [1, 2]);
    expect(group.items.first.scheduledAt, at);
    expect(group.items.first.dosageText, '1 viên · 500mg');
    expect(group.items.first.instruction, 'Sau ăn');
  });

  test('skips doses already recorded', () async {
    final result = await loadPendingReminderGroup(
      _Store([schedule(1), schedule(2)], recorded: {1}),
      payload(1),
    );
    final group = (result as PendingReminderFound).group;
    expect(group.items.map((i) => i.medicationScheduleId), [2]);
  });

  test('reports a missing schedule', () async {
    final result = await loadPendingReminderGroup(_Store([]), payload(9));
    expect(result, isA<PendingReminderScheduleMissing>());
  });

  test('reports when every dose is recorded', () async {
    final result = await loadPendingReminderGroup(
      _Store([schedule(1), schedule(2)], recorded: {1, 2}),
      payload(1),
    );
    expect(result, isA<PendingReminderAllRecorded>());
  });

  test('keeps the target schedule even if its reminder was turned off',
      () async {
    final result = await loadPendingReminderGroup(
      _Store([schedule(1, reminder: false)]),
      payload(1),
    );
    final group = (result as PendingReminderFound).group;
    expect(group.items.single.dosageText, '1 viên · 500mg');
  });
}
