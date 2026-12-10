import 'package:drugtime_mobile/core/api/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/features/adherence_history/data/models/adherence_history_api_mapper.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history_failure.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/utils/adherence_history_format.dart';
import 'adherence_history_test_helpers.dart';

void main() {
  late FakeHistoryRepository repo;
  late AdherenceHistoryController c;
  setUp(() {
    repo = FakeHistoryRepository();
    c = AdherenceHistoryController(repo, clock: () => historyNow)
      ..setPatient('one');
  });
  tearDown(() => c.dispose());
  test('date ranges cross the year boundary using Vietnam calendar dates', () {
    final midnight = DateTime.utc(2025, 12, 31, 17);
    final days = HistoryFormat.previousSevenDays(HistoryFormat.today(midnight));
    expect(days.first, DateTime.utc(2025, 12, 31));
    expect(days.last, DateTime.utc(2025, 12, 25));
    expect(HistoryFormat.dayPeriod(midnight), HistoryDayPeriod.morning);
    expect(HistoryFormat.dayPeriod(DateTime.utc(2026, 1, 1, 4)),
        HistoryDayPeriod.afternoon);
    expect(HistoryFormat.dayPeriod(DateTime.utc(2026, 1, 1, 11)),
        HistoryDayPeriod.evening);
  });

  test('reads the exact history range without changing the selected day',
      () async {
    await c.load();
    final from = DateTime.utc(2026, 10, 14);
    final to = DateTime.utc(2026, 10, 20);
    final history = await c.readDateRange(from: from, to: to);
    expect(repo.calls.last, (from: from, to: to, mode: HistoryMode.date));
    expect(history?.dates.single.doses, hasLength(4));
    expect(c.selectedDay, c.today);
    expect(c.history?.to, c.today);
    await expectLater(
        c.readDateRange(from: from, to: to.add(const Duration(days: 2))),
        throwsA(isA<HistoryFailure>()
            .having((e) => e.kind, 'kind', HistoryFailureKind.validation)));
  });

  test('rejects a mismatched patient, range or grouping from range reads',
      () async {
    final from = DateTime.utc(2026, 10, 1);
    for (final override in [
      {'patient_id': 'other'},
      {'from': '2026-10-02'},
      historyFixture(mode: HistoryMode.medication),
    ]) {
      repo.transform = (_) =>
          AdherenceHistoryApiMapper.parse({...historyFixture(), ...override});
      await expectLater(
        c.readDateRange(from: from, to: c.today),
        throwsA(isA<HistoryFailure>()
            .having((e) => e.kind, 'kind', HistoryFailureKind.invalidResponse)),
      );
    }
  });

  test('range response cannot restore data after account change or revoke',
      () async {
    repo.delayed = true;
    final from = DateTime.utc(2026, 10, 1);
    final old = c.readDateRange(from: from, to: c.today);
    c.setPatient('two');
    final current = c.readDateRange(from: from, to: c.today);
    c.revoke();
    repo.pending[0].complete(AdherenceHistoryApiMapper.parse(historyFixture()));
    repo.pending[1].complete(
        AdherenceHistoryApiMapper.parse(historyFixture(patient: 'two')));
    expect(await old, isNull);
    expect(await current, isNull);
    expect(c.history, isNull);
    expect(c.error?.kind, HistoryFailureKind.consent);
  });

  for (final (code, kind) in [
    (401, HistoryFailureKind.unauthorized),
    (403, HistoryFailureKind.forbidden),
  ]) {
    test('range access failure $code also clears active day history', () async {
      await c.load();
      final revision = c.accessRevision;
      repo.failure = ApiException('Denied', statusCode: code);
      await expectLater(
          c.readDateRange(from: DateTime.utc(2026, 10, 1), to: c.today),
          throwsA(isA<HistoryFailure>().having((e) => e.kind, 'kind', kind)));
      expect(c.accessRevision, greaterThan(revision));
      expect(c.history, isNull);
      expect(c.error?.kind, kind);
    });
  }
  test('today is selected, same-month day is inline, crossing month reloads',
      () async {
    await c.load();
    expect(c.selectedDay, DateTime.utc(2026, 10, 21));
    final revision = c.accessRevision;
    await c.selectDay(DateTime.utc(2026, 10, 19));
    expect(repo.calls.length, 1);
    expect(c.selectedGroup?.doses.length, 4);
    await c.selectDay(DateTime.utc(2026, 9, 30));
    expect(c.selectedDay, DateTime.utc(2026, 9, 30));
    expect(c.selectedMonth, DateTime.utc(2026, 9));
    expect(repo.calls.last.to, DateTime.utc(2026, 9, 30));
    expect(c.accessRevision, revision);
    await c.selectDay(DateTime.utc(2026, 10, 22));
    expect(c.selectedDay, DateTime.utc(2026, 9, 30));
    await c.changeMonth(1);
    expect(c.selectedDay, c.today);
    await c.changeMonth(-1);
    expect(c.selectedDay, DateTime.utc(2026, 9, 1));
  });
  test('mode back preserves chosen day and reloads date groups', () async {
    await c.load();
    await c.selectDay(DateTime.utc(2026, 10, 19));
    await c.changeMode(HistoryMode.medication);
    expect(c.selectedDay, DateTime.utc(2026, 10, 19));
    await c.changeMode(HistoryMode.date);
    expect(repo.calls.last.mode, HistoryMode.date);
    expect(c.selectedGroup?.doses.length, 4);
    final revision = c.accessRevision;
    c.revoke();
    expect(c.accessRevision, greaterThan(revision));
    expect(c.history, isNull);
  });
  test('old account completion cannot replace new account data', () async {
    repo.delayed = true;
    final old = c.load();
    c.setPatient('two');
    final fresh = c.load();
    repo.pending[1].complete(
        AdherenceHistoryApiMapper.parse(historyFixture(patient: 'two')));
    await fresh;
    repo.pending[0].complete(AdherenceHistoryApiMapper.parse(historyFixture()));
    await old;
    expect(c.history?.patientId, 'two');
  });
  test('completion after dispose does not notify or restore data', () async {
    final delayed = FakeHistoryRepository()..delayed = true;
    final d = AdherenceHistoryController(delayed, clock: () => historyNow)
      ..setPatient('one');
    var notifications = 0;
    d.addListener(() => notifications++);
    final pending = d.load();
    d.dispose();
    final before = notifications;
    delayed.pending.single
        .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
    await pending;
    expect(d.history, isNull);
    expect(notifications, before);
  });
  test('default range, switch mode keeps month, no future month', () async {
    await c.load();
    expect(repo.calls.single.to, DateTime.utc(2026, 10, 21));
    await c.changeMonth(-1);
    expect(repo.calls.last.to, DateTime.utc(2026, 9, 30));
    await c.changeMode(HistoryMode.medication);
    expect(c.selectedMonth, DateTime.utc(2026, 9));
    expect(repo.calls.last.mode, HistoryMode.medication);
    await c.changeMonth(2);
    expect(c.selectedMonth, DateTime.utc(2026, 9));
  });
  test(
      'latest read wins, data clears before next request and old error ignored',
      () async {
    await c.load();
    repo.delayed = true;
    final first = c.load();
    expect(c.history, isNull);
    final second = c.changeMode(HistoryMode.medication);
    repo.pending[1].complete(AdherenceHistoryApiMapper.parse(
        historyFixture(mode: HistoryMode.medication)));
    await second;
    repo.pending[0]
        .completeError(const HistoryFailure(HistoryFailureKind.network));
    await first;
    expect(c.history?.mode, HistoryMode.medication);
    expect(c.error, isNull);
  });
  test('content changes do not replay on group toggles', () async {
    await c.load();
    final loaded = c.contentRevision;
    c.toggleMedication(7);
    expect(c.contentRevision, loaded);
    await c.selectDay(DateTime.utc(2026, 10, 19));
    expect(c.contentRevision, greaterThan(loaded));
    final selected = c.contentRevision;
    await c.selectDay(DateTime.utc(2026, 10, 19));
    expect(c.contentRevision, selected);
  });
  test(
      'Home confirmation projection matches one occurrence and clears by patient',
      () async {
    repo.statuses = [];
    await c.load();
    final at = DateTime.parse('2026-10-19T08:00:00+07:00');
    final confirmed = HistoryDose(
      medicationId: 9,
      medicationName: 'Dose A',
      scheduleId: 90,
      scheduledAt: at,
      takenAt: null,
      status: HistoryDoseStatus.pending,
      statusSource: 'inferred',
    );
    final adjacent = HistoryDose(
      medicationId: 9,
      medicationName: 'Dose B',
      scheduleId: 91,
      scheduledAt: at,
      takenAt: null,
      status: HistoryDoseStatus.pending,
      statusSource: 'inferred',
    );

    c.projectHomeConfirmation((90, at), 3);
    expect(c.isHomeConfirmed(confirmed), isTrue);
    expect(c.isHomeConfirmed(adjacent), isFalse);

    c.setPatient('two');
    expect(c.isHomeConfirmed(confirmed), isFalse);
  });
  test('Home projection reconciles when API returns the same occurrence',
      () async {
    repo.statuses = [];
    await c.load();
    final at = DateTime.parse('2026-10-19T08:00:00+07:00');
    final dose = HistoryDose(
      medicationId: 9,
      medicationName: 'Dose A',
      scheduleId: 90,
      scheduledAt: at,
      takenAt: at,
      status: HistoryDoseStatus.taken,
      statusSource: 'recorded',
    );
    c.projectHomeConfirmation((90, at), 3);
    expect(c.isHomeConfirmed(dose), isTrue);
    repo.transform = (data) => AdherenceHistory(
          patientId: data.patientId,
          from: data.from,
          to: data.to,
          asOf: data.asOf,
          mode: data.mode,
          summary: data.summary,
          dates: [
            DateHistoryGroup(
              DateTime.utc(2026, 10, 19),
              const AdherenceSummary(
                total: 1,
                taken: 1,
                late: 0,
                missed: 0,
                pending: 0,
                counted: 1,
                rate: 100,
              ),
              [dose],
            ),
          ],
        );

    await c.load();

    expect(c.isHomeConfirmed(dose), isFalse);
  });
  test('revocation and account switch invalidate old completions', () async {
    repo.delayed = true;
    final first = c.load();
    c.revoke();
    repo.pending.single
        .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
    await first;
    expect(c.history, isNull);
    expect(c.error?.kind, HistoryFailureKind.consent);
    c.setPatient('two');
    repo.delayed = false;
    await c.load();
    expect(c.error?.kind, HistoryFailureKind.invalidResponse);
    expect(c.history, isNull);
  });
  test(
      'forbidden clears data, later successful reload and independent expansion',
      () async {
    await c.load();
    c.toggleMedication(7);
    expect(c.expanded(7), isTrue);
    c.toggleMedication(8);
    c.toggleMedication(7);
    expect(c.expanded(7), isFalse);
    expect(c.expanded(8), isTrue);
    repo.failure = const HistoryFailure(HistoryFailureKind.forbidden);
    await c.load();
    expect(c.history, isNull);
    expect(c.error?.removesAccess, isTrue);
    repo.failure = null;
    await c.load();
    expect(c.history, isNotNull);
  });

  group('adhoc-20261130-client-data-cache', () {
    test('refresh keeps history and does not set loading (AC2)', () async {
      await c.load();
      final before = c.history;
      repo.delayed = true;
      final refresh = c.refresh();
      expect(c.loading, isFalse);
      expect(c.history, same(before));
      repo.pending.single
          .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
      await refresh;
      expect(c.history, isNotNull);
      expect(c.history, isNot(same(before)));
      expect(repo.calls.length, 2);
      expect(c.stale, isFalse);
    });
    for (final error in [
      const HistoryFailure(HistoryFailureKind.forbidden),
      const ApiException('denied', statusCode: 403),
    ]) {
      test('refresh ${error.runtimeType} forbidden clears history (AC5)',
          () async {
        await c.load();
        repo.failure = error;
        await c.refresh();
        expect(c.history, isNull);
        expect(c.error?.removesAccess, isTrue);
        expect(c.stale, isFalse);
      });
    }
    test('refresh network failure keeps history and marks stale (AC12)',
        () async {
      await c.load();
      repo.failure = const HistoryFailure(HistoryFailureKind.network);
      await c.refresh();
      expect(c.history, isNotNull);
      expect(c.error, isNull);
      expect(c.stale, isTrue);
      repo.failure = null;
      await c.refresh();
      expect(c.stale, isFalse);
    });
    test('refresh without data behaves like load (AC4)', () async {
      repo.delayed = true;
      final first = c.refresh();
      expect(c.loading, isTrue);
      repo.pending.single
          .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
      await first;
      expect(c.history, isNotNull);
    });
    test('refresh result after revoke is ignored (AC5)', () async {
      await c.load();
      repo.delayed = true;
      final refresh = c.refresh();
      c.revoke();
      repo.pending.single
          .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
      await refresh;
      expect(c.history, isNull);
      expect(c.error?.kind, HistoryFailureKind.consent);
    });
    test('refresh result after patient switch is ignored (AC6)', () async {
      await c.load();
      repo.delayed = true;
      final refresh = c.refresh();
      c.setPatient('two');
      expect(c.history, isNull);
      repo.pending.single
          .complete(AdherenceHistoryApiMapper.parse(historyFixture()));
      await refresh;
      expect(c.history, isNull);
    });
  });
}
