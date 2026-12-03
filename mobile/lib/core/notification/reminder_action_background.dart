import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/reminder/data/pending_reminder_group.dart';
import '../contracts/dose_outbox.dart';
import '../storage/local_db/local_db.dart';
import '../storage/local_db/local_medication_store.dart';
import '../storage/local_db/sqlite_dose_outbox.dart';
import '../storage/secure_storage.dart';
import '../sync/background_sync.dart';
import 'notification_id.dart';
import 'reminder_notification_scheduler.dart';

/// Nút "Đã uống" trên thông báo nhắc, bấm khi app không mở (AC6a): ghi mọi liều chưa ghi
/// của nhóm cùng giờ, hủy thông báo chính và thông báo lặp, rồi đồng bộ.
///
/// Chạy ở isolate nền do flutter_local_notifications dựng, nên tự mở DB và phiên.
@pragma('vm:entry-point')
Future<void> onReminderActionInBackground(NotificationResponse response) async {
  final localDb = LocalDb(SecureStorage());
  final outbox = SqliteDoseOutbox(localDb: localDb);
  try {
    await recordTakeDoseAction(
      response,
      store: SqliteLocalMedicationStore(localDb),
      outbox: outbox,
      cancel: FlutterLocalNotificationsPlugin().cancel,
      sync: runBackgroundSync,
    );
  } catch (error, stack) {
    // Không có UI ở isolate nền; liều đã ghi vẫn nằm trong outbox, app gửi khi mở lại.
    debugPrint('Reminder background action failed: $error\n$stack');
  } finally {
    // Không đóng localDb: sqflite_sqlcipher dùng chung kết nối theo đường dẫn giữa các engine,
    // đóng ở đây sẽ đóng luôn DB của app nếu app đang chạy (cùng cách task 3.19).
    await outbox.dispose();
  }
}

/// Lõi của [onReminderActionInBackground], nhận phụ thuộc để kiểm thử.
/// Trả về số liều vừa ghi. Outbox idempotent theo `(medication_schedule_id, scheduled_at)`,
/// nên bấm lặp hoặc đã xác nhận trong app thì vẫn chỉ một bản ghi mỗi liều.
Future<int> recordTakeDoseAction(
  NotificationResponse response, {
  required LocalMedicationStore store,
  required DoseOutbox outbox,
  required Future<void> Function(int id) cancel,
  required Future<bool> Function() sync,
  DateTime Function()? clock,
}) async {
  if (response.actionId != ReminderNotificationScheduler.actionTakeDose) {
    return 0;
  }
  final payload = NotificationPayload.tryParse(response.payload);
  if (payload == null) return 0;

  final pending = await loadPendingReminderGroup(store, payload);
  final occurrences = <(int, DateTime)>{
    (payload.medicationScheduleId, payload.scheduledAt),
  };
  var recorded = 0;
  if (pending is PendingReminderFound) {
    final takenAt = (clock ?? DateTime.now)().toUtc();
    for (final item in pending.group.items) {
      await outbox.enqueue(
        medicationScheduleId: item.medicationScheduleId,
        scheduledAt: item.scheduledAt,
        takenAt: takenAt,
      );
      occurrences.add((item.medicationScheduleId, item.scheduledAt));
      recorded++;
    }
  }

  for (final (scheduleId, scheduledAt) in occurrences) {
    await cancel(notificationIdFor(scheduleId, scheduledAt));
    await cancel(repeatNotificationIdFor(scheduleId, scheduledAt));
  }
  await sync();
  return recorded;
}
