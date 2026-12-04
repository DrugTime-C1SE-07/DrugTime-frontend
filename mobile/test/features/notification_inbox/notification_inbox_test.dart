import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/notification_inbox/notification_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 4, 5); // 12:00 giờ Việt Nam

HistoryDose _dose(int id, DateTime at, HistoryDoseStatus status) => HistoryDose(
      medicationId: id,
      medicationName: 'Thuốc $id',
      scheduleId: id,
      scheduledAt: at,
      takenAt: null,
      status: status,
      statusSource: 'test',
    );

DateHistoryGroup _group(List<HistoryDose> doses) => DateHistoryGroup(
      DateTime.utc(2026, 12, 4),
      const AdherenceSummary(
          total: 0, taken: 0, late: 0, missed: 0, pending: 0, counted: 0, rate: null),
      doses,
    );

void main() {
  test('only fired reminders within 7 days, newest first, kind by status', () {
    final items = buildInbox([
      _group([
        _dose(1, _now.subtract(const Duration(hours: 4)), HistoryDoseStatus.taken),
        _dose(2, _now.subtract(const Duration(hours: 1)), HistoryDoseStatus.pending),
        _dose(3, _now.add(const Duration(hours: 1)), HistoryDoseStatus.pending),
        _dose(4, _now.subtract(const Duration(days: 2)), HistoryDoseStatus.missed),
        _dose(5, _now.subtract(const Duration(days: 8)), HistoryDoseStatus.missed),
      ]),
    ], _now);

    expect(items.map((i) => i.dose.scheduleId), [2, 1, 4]);
    expect(items.map((i) => i.kind),
        [InboxKind.due, InboxKind.done, InboxKind.missed]);
  });

  test('marking read persists and lowers the unread count', () async {
    final store = MemoryInboxReadStore();
    final c = NotificationInboxController(store);
    await c.load();
    final items = buildInbox([
      _group([
        _dose(1, _now.subtract(const Duration(hours: 1)), HistoryDoseStatus.pending),
        _dose(2, _now.subtract(const Duration(hours: 2)), HistoryDoseStatus.missed),
      ]),
    ], _now);
    expect(c.unreadCount(items), 2);

    await c.markRead([items.first]);

    expect(c.isRead(items.first), isTrue);
    expect(c.unreadCount(items), 1);
    final reloaded = NotificationInboxController(store);
    await reloaded.load();
    expect(reloaded.isRead(items.first), isTrue);
    expect(reloaded.isRead(items.last), isFalse);
  });
}
