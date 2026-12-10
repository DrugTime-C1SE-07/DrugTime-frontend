import '../../../core/storage/local_db/local_medication_store.dart';
import '../../../core/storage/local_db/local_models.dart';
import '../../adherence_history/domain/entities/adherence_history.dart';
import '../../adherence_history/domain/schedule_occurrences.dart';
import '../../home/presentation/home_schedule_controller.dart';
import '../../medication/domain/entities/medication.dart';

class SimpleModeNextDose {
  const SimpleModeNextDose({
    required this.dose,
    required this.dosageText,
    required this.mealText,
    required this.canConfirm,
    this.isPendingSync = false,
  });

  final HistoryDose dose;
  final String dosageText;
  final String mealText;
  final bool canConfirm;
  final bool isPendingSync;
}

abstract final class SimpleModeNextDoseSelector {
  static SimpleModeNextDose? selectNext({
    required Iterable<HistoryDose> doses,
    required DateTime now,
    LocalMedicationSchedule? Function(int scheduleId)? scheduleOf,
    Medication? Function(HistoryDose dose)? medicationOf,
    bool Function(HistoryDose dose)? isPendingSync,
  }) {
    final pending = doses
        .where((d) => d.status == HistoryDoseStatus.pending)
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

    if (pending.isEmpty) return null;

    HistoryDose? chosen;
    for (final dose in pending) {
      if (HomeScheduleController.canConfirm(dose, now)) {
        chosen = dose;
        break;
      }
    }
    chosen ??= pending.where((d) => d.scheduledAt.isAfter(now)).firstOrNull;
    if (chosen == null) return null;

    return describe(
      chosen,
      now: now,
      schedule: scheduleOf?.call(chosen.scheduleId),
      medication: medicationOf?.call(chosen),
      pendingSync: isPendingSync?.call(chosen) ?? false,
    );
  }

  static SimpleModeNextDose describe(
    HistoryDose dose, {
    required DateTime now,
    LocalMedicationSchedule? schedule,
    Medication? medication,
    required bool pendingSync,
  }) {
    return SimpleModeNextDose(
      dose: dose,
      dosageText: formatDosageText(schedule: schedule, medication: medication),
      mealText: switch (medication) {
        Medication(hasIntakeTiming: true, timing: IntakeTiming.anytime) =>
          'Không phụ thuộc bữa ăn',
        Medication(hasIntakeTiming: true, :final timing) => timing.label,
        _ => 'Chưa có hướng dẫn bữa ăn',
      },
      canConfirm: HomeScheduleController.canConfirm(dose, now) && !pendingSync,
      isPendingSync: pendingSync,
    );
  }

  static String formatDosageText({
    LocalMedicationSchedule? schedule,
    Medication? medication,
  }) {
    final amount = schedule?.quantityPerDose.trim();
    final quantity = amount != null && amount.isNotEmpty
        ? amount
        : medication?.dosePerIntake
            .toString()
            .replaceFirst(RegExp(r'\.0$'), '');
    if (quantity == null) return 'Chưa có liều lượng';
    final unit = medication?.unit.trim();
    return unit == null || unit.isEmpty ? quantity : '$quantity $unit';
  }
}

abstract final class SimpleModeOfflineDoseLoader {
  static Future<List<HistoryDose>> loadTodayPending({
    required LocalMedicationStore store,
    required String patientId,
    required DateTime now,
  }) async {
    final schedules = await store.getActiveSchedules(patientId: patientId);
    final vn = now.toUtc().add(const Duration(hours: 7));
    final today = DateTime.utc(vn.year, vn.month, vn.day);
    final result = <HistoryDose>[];

    for (final s in schedules) {
      if (!s.reminderEnabled) continue;
      if (!s.daysOfWeek.contains(today.weekday)) continue;
      final at = scheduleInstant(today, s.intakeTime);
      if (at.isBefore(s.effectiveFrom)) continue;
      if (s.endedAt != null && !at.isBefore(s.endedAt!)) continue;

      final inWindowOrUpcoming =
          !now.isBefore(at.subtract(const Duration(minutes: 30))) &&
                  !now.isAfter(at.add(const Duration(minutes: 120))) ||
              at.isAfter(now);
      if (!inWindowOrUpcoming) continue;

      final logged = await store.hasDoseLog(
        medicationScheduleId: s.id,
        scheduledAt: at,
      );
      if (logged) continue;

      result.add(
        HistoryDose(
          medicationId: s.medicationId,
          medicationName: s.medicationName,
          scheduleId: s.id,
          scheduledAt: at,
          takenAt: null,
          status: HistoryDoseStatus.pending,
          statusSource: 'offline_local',
        ),
      );
    }

    result.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return result;
  }
}
