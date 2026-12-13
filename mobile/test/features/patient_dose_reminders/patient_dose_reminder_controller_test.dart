import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/core/api/api_exception.dart';
import 'package:drugtime_mobile/features/patient_dose_reminders/data/patient_dose_reminder_repository.dart';
import 'package:drugtime_mobile/features/patient_dose_reminders/presentation/patient_dose_reminder_controller.dart';

class ReminderRepo extends PatientDoseReminderRepository {
  ReminderRepo() : super(ApiClient(baseUrl: Uri.parse('https://test.invalid')));
  final sent = <String>[];
  Completer<ReminderReceipt>? pending;
  bool timeout = false;
  int reads = 0;
  Duration? cooldown;
  ApiException? sendError;
  int remaining = 3;
  DateTime? windowStart, windowEnd;
  @override
  Future<ReminderState> status(String patientId, OccurrenceKey key) async {
    reads++;
    return ReminderState(
        last: null,
        sent: 3 - remaining,
        remaining: remaining,
        max: 3,
        windowStart: windowStart ?? key.$2.add(const Duration(minutes: 30)),
        windowEnd: windowEnd ?? key.$2.add(const Duration(minutes: 120)));
  }

  @override
  Future<ReminderReceipt> send(
      String patientId, OccurrenceKey key, String uuid) async {
    sent.add(uuid);
    if (sendError case final e?) throw e;
    if (timeout) throw const ApiException('timeout', isTransient: true);

    if (cooldown != null) {
      throw ApiException('cooldown', statusCode: 429, retryAfter: cooldown);
    }
    return pending?.future ??
        ReminderReceipt(
            1,
            patientId,
            key.$1,
            key.$2,
            DateTime.utc(2026, 11, 19, 2),
            DateTime.utc(2026, 11, 19, 2, 10),
            'accepted');
  }
}

void main() {
  final key = (2, DateTime.utc(2026, 11, 19, 1));
  final now = DateTime.utc(2026, 11, 19, 2);
  test('timeout retries exact UUID and double tap creates only one request',
      () async {
    final repo = ReminderRepo()..timeout = true;
    final controller = PatientDoseReminderController(repo, clock: () => now)
      ..select('mother');
    await controller.send(key);
    repo.timeout = false;
    repo.pending = Completer();
    final pending = controller.send(key);
    await controller.send(key);
    expect(repo.sent.length, 2);
    expect(repo.sent[0], repo.sent[1]);
    repo.pending!.complete(ReminderReceipt(1, 'mother', 2, key.$2, now,
        now.add(const Duration(minutes: 10)), 'accepted'));
    await pending;
    expect(controller.message(key), 'Đã gửi yêu cầu nhắc');
    expect(controller.wait(key), const Duration(minutes: 10));
    controller.dispose();
  });
  test('server Retry-After determines countdown and clears on patient switch',
      () async {
    final repo = ReminderRepo()..cooldown = const Duration(seconds: 17);
    final controller = PatientDoseReminderController(repo, clock: () => now)
      ..select('mother');
    await controller.send(key);
    expect(controller.wait(key), const Duration(seconds: 17));
    controller.select('father');
    expect(controller.wait(key), Duration.zero);
    expect(controller.receipt(key), isNull);
    controller.dispose();
  });
  test('late send response cannot restore previous patient state', () async {
    final repo = ReminderRepo()..pending = Completer();
    final controller = PatientDoseReminderController(repo, clock: () => now)
      ..select('mother');
    final pending = controller.send(key);
    await Future<void>.delayed(Duration.zero);
    controller.select(null);
    repo.pending!.complete(
        ReminderReceipt(1, 'mother', 2, key.$2, now, now, 'accepted'));
    await pending;
    expect(controller.receipt(key), isNull);
    expect(controller.message(key), isNull);
    controller.dispose();
  });

  group('cửa sổ nhắc 30–120 phút và hạn mức 3 lần (AC8)', () {
    Future<PatientDoseReminderController> loaded(
        ReminderRepo repo, DateTime at) async {
      final c = PatientDoseReminderController(repo, clock: () => at)
        ..select('mother');
      await c.loadStatus(key);
      return c;
    }

    test('blocked theo đồng hồ: chưa mở, đang mở (cả hai biên), đã đóng',
        () async {
      final repo = ReminderRepo();
      final start = key.$2.add(const Duration(minutes: 30));
      final end = key.$2.add(const Duration(minutes: 120));
      final early =
          await loaded(repo, start.subtract(const Duration(microseconds: 1)));
      expect(early.blocked(key)?.kind, ReminderBlockKind.notOpen);
      expect(early.blocked(key)?.opensAt, start);
      expect((await loaded(repo, start)).blocked(key), isNull);
      expect((await loaded(repo, end)).blocked(key), isNull);
      final late = await loaded(repo, end.add(const Duration(microseconds: 1)));
      expect(late.blocked(key)?.kind, ReminderBlockKind.closed);
      await late.send(key);
      expect(repo.sent, isEmpty);
    });

    test('hết lượt (remaining 0) → limitReached, không gửi', () async {
      final repo = ReminderRepo()..remaining = 0;
      final c = await loaded(repo, now);
      expect(c.blocked(key)?.kind, ReminderBlockKind.limitReached);
      await c.send(key);
      expect(repo.sent, isEmpty);
    });

    test('gửi thành công giảm số lần còn lại; lần thứ 3 khóa nút', () async {
      final repo = ReminderRepo()..remaining = 1;
      final c = await loaded(repo, now);
      expect(c.blocked(key), isNull);
      await c.send(key);
      expect(repo.sent, hasLength(1));
      expect(c.blocked(key)?.kind, ReminderBlockKind.limitReached);
    });

    for (final (status, detail, kind) in [
      (422, 'reminder_window_not_open', ReminderBlockKind.notOpen),
      (422, 'reminder_window_closed', ReminderBlockKind.closed),
      (429, 'reminder_limit_reached', ReminderBlockKind.limitReached),
    ]) {
      test('server $status $detail → chặn, không đếm ngược 600 giây', () async {
        final repo = ReminderRepo()
          ..sendError =
              ApiException('{"detail":"$detail"}', statusCode: status);
        final c = await loaded(repo, now);
        await c.send(key);
        expect(c.blocked(key)?.kind, kind);
        expect(c.wait(key), Duration.zero);
        expect(c.message(key), isNotNull);
      });
    }

    test('429 cooldown cũ vẫn đếm ngược theo Retry-After', () async {
      final repo = ReminderRepo()
        ..sendError = const ApiException('{"detail":"reminder_cooldown"}',
            statusCode: 429, retryAfter: Duration(seconds: 30));
      final c = await loaded(repo, now);
      await c.send(key);
      expect(c.blocked(key), isNull);
      expect(c.wait(key), const Duration(seconds: 30));
    });
  });

  test('status thiếu field cửa sổ/hạn mức → FormatException (contract)',
      () async {
    final repo = PatientDoseReminderRepository(ApiClient(
        baseUrl: Uri.parse('https://test.invalid'),
        httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'patient_id': 'mother',
              'schedule_id': key.$1,
              'scheduled_at': key.$2.toIso8601String(),
              'last_reminder': null,
            }),
            200,
            headers: {'content-type': 'application/json'}))));
    expect(() => repo.status('mother', key), throwsFormatException);
  });

  test('status đủ field → ReminderState', () async {
    final repo = PatientDoseReminderRepository(ApiClient(
        baseUrl: Uri.parse('https://test.invalid'),
        httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'patient_id': 'mother',
              'schedule_id': key.$1,
              'scheduled_at': key.$2.toIso8601String(),
              'last_reminder': null,
              'reminders_sent': 1,
              'reminders_remaining': 2,
              'max_reminders': 3,
              'reminder_window_start': '2026-11-19T08:30:00+07:00',
              'reminder_window_end': '2026-11-19T10:00:00+07:00',
            }),
            200,
            headers: {'content-type': 'application/json'}))));
    final state = await repo.status('mother', key);
    expect(state.remaining, 2);
    expect(state.windowStart, DateTime.utc(2026, 11, 19, 1, 30));
    expect(state.windowEnd, DateTime.utc(2026, 11, 19, 3));
  });
}
