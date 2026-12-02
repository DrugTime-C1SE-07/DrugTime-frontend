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
    required this.canConfirm,
    this.isPendingSync = false,
  });

  final HistoryDose dose;
  final String dosageText;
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

    final pendingSync = isPendingSync?.call(chosen) ?? false;
    final canConfirm =
        HomeScheduleController.canConfirm(chosen, now) && !pendingSync;
    final dosageText = formatDosageText(
      schedule: scheduleOf?.call(chosen.scheduleId),
      medication: medicationOf?.call(chosen),
    );

    return SimpleModeNextDose(
      dose: chosen,
      dosageText: dosageText,
      canConfirm: canConfirm,
      isPendingSync: pendingSync,
    );
  }

  static String formatDosageText({
    LocalMedicationSchedule? schedule,
    Medication? medication,
  }) {
    if (schedule != null) {
      final base = '${schedule.quantityPerDose} viên';
      final strength = schedule.strengthText?.trim();
      return (strength != null && strength.isNotEmpty)
          ? '$base · $strength'
          : base;
    }
    if (medication != null) {
      final qty =
          medication.dosePerIntake == medication.dosePerIntake.roundToDouble()
              ? medication.dosePerIntake.toInt().toString()
              : medication.dosePerIntake.toString();
      final base = '$qty ${medication.unit}';
      final strength = medication.strength.trim();
      return strength.isNotEmpty ? '$base · $strength' : base;
    }
    return '1 liều';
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
