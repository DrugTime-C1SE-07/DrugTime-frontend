import 'package:drugtime_mobile/core/notification/notification_id.dart';
import 'package:drugtime_mobile/core/notification/reminder_action_background.dart';
import 'package:drugtime_mobile/core/notification/reminder_notification_scheduler.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_db.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_medication_store.dart';
import 'package:drugtime_mobile/core/storage/local_db/sqlite_dose_outbox.dart';
import 'package:drugtime_mobile/features/reminder/data/pending_reminder_group.dart';
import 'package:drugtime_mobile/features/reminder/presentation/state/dose_reminder_controller.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../features/reminder/notification_navigation_flow_test.dart'
    show FakeTestReminderScheduler;
import '../../features/reminder/pending_reminder_group_test.dart' show schedule;

class _TestLocalDb implements LocalDb {
  _TestLocalDb(this._db);
  final Database _db;

  @override
  Future<Database> get database async => _db;

  @override
  Future<void> close() async => _db.close();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // 2026-12-03 08:00 giờ Việt Nam.
  final at = DateTime.utc(2026, 12, 3, 1);
  final takenAt = at.add(const Duration(minutes: 3));
  late Database db;
  late SqliteLocalMedicationStore store;
  late SqliteDoseOutbox outbox;
  late List<int> cancelled;
  late int syncs;
  late bool syncResult;

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1, onCreate: LocalDb.createSchema),
    );
    store = SqliteLocalMedicationStore(_TestLocalDb(db));
    await store.replaceSchedules(
      patientId: 'p1',
      schedules: [schedule(1), schedule(2), schedule(3, time: '20:00')],
    );
    outbox = SqliteDoseOutbox(getDatabase: () async => db);
    cancelled = [];
    syncs = 0;
    syncResult = true;
  });

  tearDown(() async {
    await outbox.dispose();
    await db.close();
  });

  NotificationResponse response({
    String? actionId = ReminderNotificationScheduler.actionTakeDose,
    String? payload,
  }) =>
      NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: actionId,
        payload: payload ??
            NotificationPayload(medicationScheduleId: 1, scheduledAt: at)
                .serialize(),
      );

  Future<int> handle(NotificationResponse r) => recordTakeDoseAction(
        r,
        store: store,
        outbox: outbox,
        cancel: (id) async => cancelled.add(id),
        sync: () async {
          syncs++;
          return syncResult;
        },
        clock: () => takenAt,
      );

  Future<List<Map<String, Object?>>> rows() =>
      db.query(LocalDb.doseLogsTable, orderBy: 'medication_schedule_id');

  test(
      'take_dose enqueues every unrecorded dose and cancels main and repeat ids',
      () async {
    expect(await handle(response()), 2);

    final logs = await rows();
    expect(logs.map((r) => r['medication_schedule_id']), [1, 2]);
    expect(logs.map((r) => r['status']).toSet(), {'da_uong'});
    expect(
        cancelled,
        containsAll([
          for (final id in [1, 2]) ...[
            notificationIdFor(id, at),
            repeatNotificationIdFor(id, at),
          ],
        ]));
    expect(syncs, 1);
  });

  test('ignores other actions and invalid payload', () async {
    expect(await handle(response(actionId: null)), 0);
    expect(await handle(response(actionId: 'snooze')), 0);
    expect(await handle(response(payload: 'not-json')), 0);
    expect(await rows(), isEmpty);
    expect(cancelled, isEmpty);
    expect(syncs, 0);
  });

  test('keeps outbox when sync fails or session expired', () async {
    syncResult = false;
    expect(await handle(response()), 2);
    expect(await outbox.getPendingLogs(), hasLength(2));
  });

  test('twice gives one record per dose', () async {
    await handle(response());
    expect(await handle(response()), 0);
    expect(await rows(), hasLength(2));
    // Lần hai vẫn hủy thông báo còn sót.
    expect(
        cancelled.where((id) => id == notificationIdFor(1, at)), hasLength(2));
  });

  test('after confirmAll gives one record per dose', () async {
    final pending = await loadPendingReminderGroup(
        store, NotificationPayload(medicationScheduleId: 1, scheduledAt: at));
    final controller = DoseReminderController(
      group: (pending as PendingReminderFound).group,
      outbox: outbox,
      scheduler: FakeTestReminderScheduler(),
      clock: () => takenAt,
    );
    addTearDown(controller.dispose);
    expect(await controller.confirmAll(), isTrue);

    await handle(response());
    expect(await rows(), hasLength(2));
  });
}
