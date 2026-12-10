import 'package:flutter/widgets.dart';

import '../../../../core/api/api_exception.dart';
import '../../../../core/storage/local_db/local_models.dart';
import '../../../../core/sync/schedule_sync_service.dart';
import '../../domain/schedule_occurrences.dart';

import '../../domain/entities/adherence_history.dart';
import '../../domain/entities/adherence_history_failure.dart';
import '../../domain/repositories/adherence_history_repository.dart';
import '../utils/adherence_history_format.dart';

class AdherenceHistoryController extends ChangeNotifier {
  AdherenceHistoryController(this._repository,
      {DateTime Function()? clock, ScheduleRemoteDataSource? scheduleSource})
      : _scheduleSource = scheduleSource,
        _clock = clock ?? DateTime.now {
    selectedDay = today;
    selectedMonth = HistoryFormat.month(selectedDay);
  }

  final AdherenceHistoryRepository? _repository;
  final DateTime Function() _clock;
  final ScheduleRemoteDataSource? _scheduleSource;
  Map<DateTime, DateHistoryGroup> _upcomingGroups = {};
  Map<int, LocalMedicationSchedule> _schedulesById = {};
  late DateTime selectedMonth;
  HistoryMode mode = HistoryMode.date;
  late DateTime selectedDay;
  final Set<int> _expanded = {};
  AdherenceHistory? history;
  HistoryFailure? error;
  bool loading = false;

  /// Làm mới ngầm thất bại (không phải mất quyền); dữ liệu cũ vẫn đang hiện.
  bool stale = false;
  String? _patientId;
  int _generation = 0;
  int _accessRevision = 0;
  int _contentRevision = 0;
  bool _disposed = false;
  bool _revoked = false;
  (int, DateTime)? _homeConfirmedOccurrence;
  int? _homeConfirmationAccessRevision;

  DateTime get now => _clock();
  DateTime get today => HistoryFormat.today(now);
  bool get canGoNext => selectedMonth.isBefore(HistoryFormat.month(today));
  bool get canGoPrevious => selectedMonth.year > 1 || selectedMonth.month > 1;
  bool expanded(int id) => _expanded.contains(id);
  int get generation => _generation;
  int get accessRevision => _accessRevision;
  int get contentRevision => _contentRevision;
  DateHistoryGroup? get selectedGroup => dayGroup(selectedDay);
  LocalMedicationSchedule? scheduleById(int id) => _schedulesById[id];

  bool isHomeConfirmed(HistoryDose dose) {
    final occurrence = _homeConfirmedOccurrence;
    return !_revoked &&
        occurrence != null &&
        occurrence.$1 == dose.scheduleId &&
        occurrence.$2 == dose.scheduledAt.toUtc() &&
        !_historyContainsOccurrence(occurrence);
  }

  /// Accepts only the event the Reminder screen observed in the current Home access session.
  void projectHomeConfirmation(
      (int, DateTime) occurrence, int sourceAccessRevision) {
    if (_disposed || _revoked || _patientId == null) return;
    final normalized = (occurrence.$1, occurrence.$2.toUtc());
    if (_historyContainsOccurrence(normalized)) {
      clearHomeConfirmation();
      return;
    }
    if (_homeConfirmedOccurrence == normalized &&
        _homeConfirmationAccessRevision == sourceAccessRevision) {
      return;
    }
    _homeConfirmedOccurrence = normalized;
    _homeConfirmationAccessRevision = sourceAccessRevision;
    _notify();
  }

  void clearHomeConfirmation({bool notify = true}) {
    if (_homeConfirmedOccurrence == null &&
        _homeConfirmationAccessRevision == null) {
      return;
    }
    _homeConfirmedOccurrence = null;
    _homeConfirmationAccessRevision = null;
    if (notify) _notify();
  }

  bool _historyContainsOccurrence((int, DateTime) occurrence) =>
      (history?.dates ?? const <DateHistoryGroup>[]).any((group) => group.doses
          .any((dose) =>
              dose.scheduleId == occurrence.$1 &&
              dose.scheduledAt.toUtc() == occurrence.$2));

  void _reconcileHomeConfirmation(AdherenceHistory result) {
    final occurrence = _homeConfirmedOccurrence;
    if (occurrence == null) return;
    final returned = result.dates.any((group) => group.doses.any((dose) =>
        dose.scheduleId == occurrence.$1 &&
        dose.scheduledAt.toUtc() == occurrence.$2));
    if (returned) {
      _homeConfirmedOccurrence = null;
      _homeConfirmationAccessRevision = null;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setPatient(String? id) {
    if (_patientId == id) return;
    _homeConfirmedOccurrence = null;
    _homeConfirmationAccessRevision = null;
    _schedulesById = {};
    clear();
    _patientId = id;
    mode = HistoryMode.date;
    selectedDay = today;
    selectedMonth = HistoryFormat.month(today);
    _revoked = false;
    _notify();
  }

  void clear() {
    _homeConfirmedOccurrence = null;
    _homeConfirmationAccessRevision = null;
    _schedulesById = {};
    _accessRevision++;
    mode = HistoryMode.date;
    _invalidateRead();
    _notify();
  }

  void _invalidateRead() {
    _contentRevision++;
    _generation++;
    history = null;
    _upcomingGroups = {};
    error = null;
    _expanded.clear();
    loading = false;
    stale = false;
  }

  /// Bỏ dữ liệu đang hiện mà không đổi `_generation` của lần đọc đang chạy.
  void _dropData() {
    _contentRevision++;
    history = null;
    _upcomingGroups = {};
    _expanded.clear();
    stale = false;
  }

  void deactivate() {
    _accessRevision++;
    _invalidateRead();
    _notify();
  }

  void revoke() {
    _revoked = true;
    clear();
    error = const HistoryFailure(HistoryFailureKind.consent);
    _notify();
  }

  /// Local consent grants never authorize cached data: the next load calls PEP.
  void allowFreshRead() {
    _revoked = false;
    _notify();
  }

  Future<void> load() => _read(keep: false);

  Future<void> loadToday() {
    final day = today;
    final currentMonth = HistoryFormat.month(day);
    if (selectedDay == day &&
        selectedMonth == currentMonth &&
        mode == HistoryMode.date) {
      return refresh();
    }
    selectedDay = day;
    selectedMonth = currentMonth;
    mode = HistoryMode.date;
    return load();
  }

  /// Reads historical dates independently of the selected day/month and the
  /// projected upcoming doses. A null result means the access session ended.
  Future<AdherenceHistory?> readDateRange({
    required DateTime from,
    required DateTime to,
  }) async {
    if (_disposed) return null;
    if (_revoked) throw const HistoryFailure(HistoryFailureKind.consent);
    final patient = _patientId;
    if (patient == null) {
      throw const HistoryFailure(HistoryFailureKind.unauthorized);
    }
    final repository = _repository;
    if (repository == null) {
      throw const HistoryFailure(HistoryFailureKind.unconfigured);
    }
    if (from.year < 1 ||
        from != HistoryFormat.date(from) ||
        to != HistoryFormat.date(to) ||
        to.isBefore(from) ||
        to.isAfter(today) ||
        to.difference(from).inDays >= 90) {
      throw const HistoryFailure(HistoryFailureKind.validation);
    }
    final revision = _accessRevision;
    try {
      final result =
          await repository.fetch(from: from, to: to, mode: HistoryMode.date);
      if (_disposed || revision != _accessRevision) return null;
      if (result.patientId != patient ||
          result.mode != HistoryMode.date ||
          result.from != from ||
          result.to != to) {
        throw const HistoryFailure(HistoryFailureKind.invalidResponse);
      }
      return result;
    } on HistoryFailure catch (failure) {
      if (_disposed || revision != _accessRevision) return null;
      _invalidateRangeAccess(failure);
      rethrow;
    } on ApiException catch (exception) {
      if (_disposed || revision != _accessRevision) return null;
      final failure = HistoryFailure(switch (exception.statusCode) {
        401 => HistoryFailureKind.unauthorized,
        403 => HistoryFailureKind.forbidden,
        _ => HistoryFailureKind.unavailable,
      });
      _invalidateRangeAccess(failure);
      throw failure;
    }
  }

  void _invalidateRangeAccess(HistoryFailure failure) {
    if (!failure.removesAccess) return;
    _accessRevision++;
    _homeConfirmedOccurrence = null;
    _homeConfirmationAccessRevision = null;
    _schedulesById = {};
    _invalidateRead();
    error = failure;
    _notify();
  }

  /// Vào lại tab hoặc kéo để tải lại: dữ liệu đang hiện được giữ tới khi có kết quả mới.
  /// Vẫn gọi API (qua PEP) như [load]; chưa có dữ liệu thì giống [load].
  Future<void> refresh() => _read(
      keep:
          history != null && error == null && !_revoked && _patientId != null);

  Future<void> _read({required bool keep}) async {
    if (_disposed) return;
    if (keep) {
      _generation++;
    } else {
      _invalidateRead();
    }
    if (_revoked) {
      error = const HistoryFailure(HistoryFailureKind.consent);
      _notify();
      return;
    }
    if (_patientId == null) {
      error = const HistoryFailure(HistoryFailureKind.unauthorized);
      _notify();
      return;
    }
    if (_repository == null) {
      error = const HistoryFailure(HistoryFailureKind.unconfigured);
      _notify();
      return;
    }
    if (selectedMonth.isAfter(HistoryFormat.month(today))) {
      selectedMonth = HistoryFormat.month(today);
      selectedDay = today;
    }
    if (selectedDay.isAfter(today)) selectedDay = today;
    if (HistoryFormat.month(selectedDay) != selectedMonth) {
      selectedDay = selectedMonth;
    }
    final request = _generation;
    final patient = _patientId!;
    final requestedMode = mode;
    final range = HistoryFormat.period(selectedMonth, _clock());
    loading = !keep;
    _notify();
    try {
      final result = await _repository.fetch(
          from: range.from, to: range.to, mode: requestedMode);
      if (_disposed || request != _generation) return;
      if (result.patientId != patient ||
          result.mode != requestedMode ||
          result.from != range.from ||
          result.to != range.to) {
        throw const HistoryFailure(HistoryFailureKind.invalidResponse);
      }
      final source = _scheduleSource;
      if (source != null &&
          requestedMode == HistoryMode.date &&
          selectedMonth == HistoryFormat.month(today)) {
        final List<LocalMedicationSchedule> schedules =
            await source.fetchSchedules(patientId: patient);
        if (_disposed || request != _generation) return;
        _schedulesById = {
          for (final schedule in schedules) schedule.id: schedule
        };
        _upcomingGroups = mergeUpcomingDoses(
          schedules: schedules,
          history: result.dates,
          firstDay: selectedMonth,
          lastDay: DateTime.utc(selectedMonth.year, selectedMonth.month + 1, 0),
          now: _clock(),
        );
      }
      _reconcileHomeConfirmation(result);
      history = result;
      stale = false;
    } on ApiException catch (failure) {
      if (_disposed || request != _generation) return;
      final kind = switch (failure.statusCode) {
        401 => HistoryFailureKind.unauthorized,
        403 => HistoryFailureKind.forbidden,
        _ => HistoryFailureKind.unavailable,
      };
      if (keep && kind == HistoryFailureKind.unavailable) {
        stale = true;
        return;
      }
      if (keep) _dropData();
      error = HistoryFailure(kind);
      if (error!.removesAccess) {
        _accessRevision++;
        _homeConfirmedOccurrence = null;
        _homeConfirmationAccessRevision = null;
      }
    } on HistoryFailure catch (failure) {
      if (_disposed || request != _generation) return;
      if (keep && !failure.removesAccess) {
        stale = true;
        return;
      }
      if (keep) {
        _dropData();
      } else {
        history = null;
      }
      error = failure;
      if (failure.removesAccess) {
        _accessRevision++;
        _homeConfirmedOccurrence = null;
        _homeConfirmationAccessRevision = null;
        mode = HistoryMode.date;
      }
    } finally {
      if (!_disposed && request == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> changeMonth(int delta) async {
    final target =
        DateTime.utc(selectedMonth.year, selectedMonth.month + delta);
    if (target.year < 1 || target.isAfter(HistoryFormat.month(today))) return;
    selectedMonth = target;
    selectedDay = target == HistoryFormat.month(today) ? today : target;
    await load();
  }

  Future<void> changeMode(HistoryMode value) async {
    if (mode == value) return;
    mode = value;
    await load();
  }

  Future<void> selectDay(DateTime day) async {
    final selected = HistoryFormat.date(day);
    if (selected.year < 1 ||
        selected.isAfter(today) ||
        mode != HistoryMode.date) {
      return;
    }
    if (selectedDay != selected) _contentRevision++;
    selectedDay = selected;
    if (HistoryFormat.month(selected) != selectedMonth) {
      selectedMonth = HistoryFormat.month(selected);
      await load();
    } else {
      _notify();
    }
  }

  DateHistoryGroup? dayGroup(DateTime day) {
    if (_upcomingGroups[day] case final group?) return group;
    for (final group in history?.dates ?? <DateHistoryGroup>[]) {
      if (group.date == day) return group;
    }
    return null;
  }

  void toggleMedication(int id) {
    if (!_expanded.remove(id)) _expanded.add(id);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    history = null;
    super.dispose();
  }
}

class AdherenceHistoryScope
    extends InheritedNotifier<AdherenceHistoryController> {
  const AdherenceHistoryScope(
      {super.key,
      required AdherenceHistoryController controller,
      required super.child})
      : super(notifier: controller);

  static AdherenceHistoryController of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdherenceHistoryScope>()!
      .notifier!;
  static AdherenceHistoryController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AdherenceHistoryScope>()!.notifier!;
}
