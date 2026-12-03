import '../../../core/notification/notification_id.dart';
import '../../../core/storage/local_db/local_medication_store.dart';
import '../../../core/storage/local_db/local_models.dart';
import '../domain/entities/dose_reminder.dart';

/// Kết quả dựng nhóm liều cho một thông báo nhắc.
sealed class PendingReminderGroup {
  const PendingReminderGroup();
}

/// Có ít nhất một liều chưa ghi nhận ở mốc giờ của thông báo.
final class PendingReminderFound extends PendingReminderGroup {
  const PendingReminderFound(this.group);
  final DoseReminderGroup group;
}

/// Lịch của thông báo không còn trên máy.
final class PendingReminderScheduleMissing extends PendingReminderGroup {
  const PendingReminderScheduleMissing();
}

/// Mọi liều cùng mốc giờ đã có bản ghi.
final class PendingReminderAllRecorded extends PendingReminderGroup {
  const PendingReminderAllRecorded();
}

/// Gom các thuốc cùng mốc giờ (giờ Việt Nam, CD7) với thông báo và bỏ liều đã ghi.
///
/// Dùng chung cho màn nhắc (mở từ thông báo), màn khóa và nút "Đã uống" chạy nền.
Future<PendingReminderGroup> loadPendingReminderGroup(
  LocalMedicationStore store,
  NotificationPayload payload,
) async {
  final target = await store.getScheduleById(payload.medicationScheduleId);
  if (target == null) return const PendingReminderScheduleMissing();

  final all = await store.getActiveSchedules(patientId: target.patientUserId);
  final vnTime = payload.scheduledAt.toUtc().add(const Duration(hours: 7));
  final matching = all.where((s) {
    if (s.id == target.id) return true;
    if (!s.reminderEnabled) return false;
    if (!s.daysOfWeek.contains(vnTime.weekday)) return false;
    if (payload.scheduledAt.isBefore(s.effectiveFrom)) return false;
    if (s.endedAt != null && !payload.scheduledAt.isBefore(s.endedAt!)) {
      return false;
    }
    final parts = s.intakeTime.split(':');
    if (parts.length < 2) return false;
    return int.tryParse(parts[0]) == vnTime.hour &&
        int.tryParse(parts[1]) == vnTime.minute;
  });

  final unrecorded = <LocalMedicationSchedule>[];
  for (final s in matching) {
    final recorded = await store.hasDoseLog(
      medicationScheduleId: s.id,
      scheduledAt: payload.scheduledAt,
    );
    if (!recorded) unrecorded.add(s);
  }
  if (unrecorded.isEmpty) return const PendingReminderAllRecorded();

  return PendingReminderFound(DoseReminderGroup(unrecorded.map((s) {
    final dosageText = s.strengthText != null
        ? '${s.quantityPerDose} viên · ${s.strengthText}'
        : '${s.quantityPerDose} viên';
    return DoseReminderItem(
      medicationScheduleId: s.id,
      scheduledAt: payload.scheduledAt,
      medicationName: s.medicationName,
      dosageText: dosageText,
      instruction: s.dosageForm ?? 'Đúng giờ',
    );
  })));
}
