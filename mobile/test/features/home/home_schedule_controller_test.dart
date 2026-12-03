import 'dart:async';

import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/core/api/api_exception.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history_failure.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/repositories/adherence_history_repository.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 11, 16, 5);
final _today = DateTime.utc(2026, 11, 16);
const _empty = AdherenceSummary(
    total: 0, taken: 0, late: 0, missed: 0, pending: 0, counted: 0, rate: null);

class _History implements AdherenceHistoryRepository {
  Completer<void>? waiting;
  Object? failure;
  int calls = 0;

  @override
  Future<AdherenceHistory> fetch(
      {required DateTime from,
      required DateTime to,
      required HistoryMode mode}) async {
    calls++;
    await waiting?.future;
    if (failure case final error?) throw error;
    return AdherenceHistory(
        patientId: 'p1',
        from: from,
        to: to,
        asOf: _now,
        mode: mode,
        summary: _empty);
  }
}

class _Schedules implements ScheduleRemoteDataSource {
  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules(
          {required String patientId}) async =>
      [
        LocalMedicationSchedule(
            id: 1,
            patientUserId: patientId,
            userMedicationId: 2,
            medicationId: 3,
            medicationName: 'Thuốc kiểm thử',
            quantityPerDose: '1',
            dosesPerDay: 1,
            intakeTime: '12:30:00',
            daysOfWeek: [_today.weekday],
            reminderEnabled: true,
            effectiveFrom: _today.subtract(const Duration(days: 1)),
            serverSyncedAt: _now),
      ];
}

void main() {
  test('projects a future dose and prevents duplicate offline confirmation',
      () async {
    var calls = 0;
    final response = Completer<HomeConfirmation>();
    final controller =
        HomeScheduleController(_History(), _Schedules(), (_, __) {
      calls++;
      return response.future;
    }, clock: () => _now);
    addTearDown(controller.dispose);
    controller.setAccess('p1', true);
    await controller.load();
    final dose = controller.day!.doses.single;
    expect(dose.scheduledAt, DateTime.utc(2026, 11, 16, 5, 30));
    expect(dose.status, HistoryDoseStatus.pending);
    final saving = controller.confirm(dose);
    await controller.confirm(dose);
    response.complete(HomeConfirmation.pending);
    await saving;
    await controller.confirm(dose);
    expect(calls, 1);
    expect(controller.message, 'Đang chờ đồng bộ');
    expect(dose.takenAt, isNull);
  });

  test('revocation discards a history response already in flight', () async {
    final history = _History()..waiting = Completer<void>();
    final controller = HomeScheduleController(
        history, _Schedules(), (_, __) async => HomeConfirmation.failed,
        clock: () => _now);
    addTearDown(controller.dispose);
    controller.setAccess('p1', true);
    final loading = controller.load();
    controller.setAccess('p1', false);
    history.waiting!.complete();
    await loading;
    expect(controller.day, isNull);
    expect(controller.failed, isTrue);
    expect(controller.loading, isFalse);
  });

  group('sự kiện xác nhận cho pet và timeline', () {
    Future<(HomeScheduleController, HistoryDose)> loaded(
        Future<HomeConfirmation> Function() outcome) async {
      final controller = HomeScheduleController(
          _History(), _Schedules(), (_, __) => outcome(),
          clock: () => _now);
      addTearDown(controller.dispose);
      controller.setAccess('p1', true);
      await controller.load();
      return (controller, controller.day!.doses.single);
    }

    test('synced: confirmedSeq tăng đúng 1 và ghi lastConfirmed', () async {
      final (c, dose) = await loaded(() async => HomeConfirmation.synced);
      await c.confirm(dose);
      expect(c.confirmedSeq, 1);
      expect(c.confirmFailedSeq, 0);
      expect(c.lastConfirmed, (dose.scheduleId, dose.scheduledAt.toUtc()));
    });

    test('failed và exception: confirmFailedSeq tăng, không có lastConfirmed',
        () async {
      final (c, dose) = await loaded(() async => HomeConfirmation.failed);
      await c.confirm(dose);
      expect(c.confirmFailedSeq, 1);
      final (c2, dose2) = await loaded(() async => throw StateError('x'));
      await c2.confirm(dose2);
      expect(c2.confirmFailedSeq, 1);
      expect(c.confirmedSeq + c2.confirmedSeq, 0);
      expect(c.lastConfirmed, isNull);
    });

    test('pending: không tăng seq nào', () async {
      final (c, dose) = await loaded(() async => HomeConfirmation.pending);
      await c.confirm(dose);
      expect((c.confirmedSeq, c.confirmFailedSeq), (0, 0));
      expect(c.isPending(dose), isTrue);
    });
  });

  group('adhoc-20261130-client-data-cache', () {
    Future<(HomeScheduleController, _History)> loaded() async {
      final history = _History();
      final controller = HomeScheduleController(
          history, _Schedules(), (_, __) async => HomeConfirmation.synced,
          clock: () => _now);
      addTearDown(controller.dispose);
      controller.setAccess('p1', true);
      await controller.load();
      return (controller, history);
    }

    test('reload keeps today until the result arrives (AC3)', () async {
      final (c, history) = await loaded();
      history.waiting = Completer<void>();
      final reload = c.load();
      expect(c.loading, isTrue);
      expect(c.day, isNotNull);
      history.waiting!.complete();
      await reload;
      expect(c.day, isNotNull);
      expect(c.stale, isFalse);
      expect(history.calls, 2);
    });

    for (final (name, error) in [
      (
        'HistoryFailure forbidden',
        const HistoryFailure(HistoryFailureKind.forbidden)
      ),
      ('ApiException 403', const ApiException('denied', statusCode: 403)),
      ('ApiException 401', const ApiException('expired', statusCode: 401)),
    ]) {
      test('$name on reload clears today (AC5)', () async {
        final (c, history) = await loaded();
        history.failure = error;
        await c.load();
        expect(c.day, isNull);
        expect(c.streak, isNull);
        expect(c.failed, isTrue);
        expect(c.stale, isFalse);
      });
    }

    test('network failure keeps today and marks stale (AC12)', () async {
      final (c, history) = await loaded();
      history.failure = const HistoryFailure(HistoryFailureKind.network);
      await c.load();
      expect(c.day, isNotNull);
      expect(c.failed, isFalse);
      expect(c.stale, isTrue);
    });

    test('switching patient drops cached day and late result (AC6)', () async {
      final (c, history) = await loaded();
      history.waiting = Completer<void>();
      final late = c.load();
      c.setAccess('p2', true);
      expect(c.day, isNull);
      history.waiting!.complete();
      await late;
      expect(c.day, isNull);
    });

    test('revoking access drops cached day and late result (AC5)', () async {
      final (c, history) = await loaded();
      history.waiting = Completer<void>();
      final late = c.load();
      c.setAccess('p1', false);
      expect(c.day, isNull);
      history.waiting!.complete();
      await late;
      expect(c.day, isNull);
      expect(c.stale, isFalse);
    });

    test('confirm allowed during background refresh', () async {
      final (c, history) = await loaded();
      final dose = c.day!.doses.single;
      history.waiting = Completer<void>();
      final refresh = c.load();
      final confirming = c.confirm(dose);
      history.waiting!.complete();
      await Future.wait([refresh, confirming]);
      expect(c.confirmedSeq, 1);
      expect(c.day, isNotNull);
    });
  });

  group('adhoc-20261203-reminder-lockscreen-home (AC2)', () {
    HomeScheduleController controllerFor(_History history) {
      final c = HomeScheduleController(
          history, _Schedules(), (_, __) async => HomeConfirmation.synced,
          clock: () => _now);
      addTearDown(c.dispose);
      c.setAccess('p1', true);
      return c;
    }

    test('keeps failed while retrying offline with nothing shown', () async {
      final history = _History()
        ..failure = const HistoryFailure(HistoryFailureKind.network);
      final c = controllerFor(history);
      await c.load();
      expect(c.failed, isTrue);

      history.waiting = Completer<void>();
      final flags = <bool>[];
      c.addListener(() => flags.add(c.failed));
      final retry = c.load();
      expect(c.loading, isTrue);
      expect(c.failed, isTrue);
      history.waiting!.complete();
      await retry;
      expect(c.failed, isTrue);
      expect(flags, everyElement(isTrue));
    });

    test('keeps stale while retrying offline with today shown', () async {
      final history = _History();
      final c = controllerFor(history);
      await c.load();
      history.failure = const HistoryFailure(HistoryFailureKind.network);
      await c.load();
      expect(c.stale, isTrue);

      history.waiting = Completer<void>();
      final flags = <bool>[];
      c.addListener(() => flags.add(c.stale));
      final retry = c.load();
      expect(c.stale, isTrue);
      history.waiting!.complete();
      await retry;
      expect(flags, everyElement(isTrue));
    });

    test('success clears failed and stale', () async {
      final history = _History()
        ..failure = const HistoryFailure(HistoryFailureKind.network);
      final c = controllerFor(history);
      await c.load();
      expect(c.failed, isTrue);
      history.failure = null;
      await c.load();
      expect(c.failed, isFalse);
      expect(c.stale, isFalse);
      expect(c.day, isNotNull);
    });
  });
}
