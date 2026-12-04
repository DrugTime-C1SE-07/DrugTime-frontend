import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../adherence_history/domain/entities/adherence_history.dart';

/// Kind of a reminder entry in the "Thông báo" list, derived from the dose status.
enum InboxKind { due, missed, done }

/// One reminder that has already fired: its dose and whether the user opened it.
class InboxItem {
  const InboxItem({required this.id, required this.dose, required this.kind});

  final String id;
  final HistoryDose dose;
  final InboxKind kind;
}

/// Reminders shown in the list: doses whose time has come within [window], newest first.
///
/// Built from the reminder history already on the device, so the list needs no API.
List<InboxItem> buildInbox(
  Iterable<DateHistoryGroup> groups,
  DateTime now, {
  Duration window = const Duration(days: 7),
}) {
  final from = now.subtract(window);
  final items = [
    for (final group in groups)
      for (final dose in group.doses)
        if (!dose.scheduledAt.isAfter(now) && dose.scheduledAt.isAfter(from))
          InboxItem(
            id: inboxId(dose),
            dose: dose,
            kind: switch (dose.status) {
              HistoryDoseStatus.taken || HistoryDoseStatus.late => InboxKind.done,
              HistoryDoseStatus.missed => InboxKind.missed,
              _ => InboxKind.due,
            },
          ),
  ]..sort((a, b) => b.dose.scheduledAt.compareTo(a.dose.scheduledAt));
  return items;
}

String inboxId(HistoryDose dose) =>
    '${dose.scheduleId}@${dose.scheduledAt.toUtc().toIso8601String()}';

/// Persists which reminder entries were read, on this device only.
abstract interface class InboxReadStore {
  Future<Set<String>> read();
  Future<void> write(Set<String> ids);
}

class SharedPreferencesInboxReadStore implements InboxReadStore {
  static const storageKey = 'drugtime.inbox.read';

  @override
  Future<Set<String>> read() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(storageKey) ?? const []).toSet();
  }

  @override
  Future<void> write(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(storageKey, ids.toList());
  }
}

class MemoryInboxReadStore implements InboxReadStore {
  Set<String> ids = {};

  @override
  Future<Set<String>> read() async => {...ids};

  @override
  Future<void> write(Set<String> value) async => ids = {...value};
}

/// Read/unread state of the "Thông báo" list.
class NotificationInboxController extends ChangeNotifier {
  NotificationInboxController(this._store);

  /// Keep only the newest ids; older entries already fell out of the 7-day list.
  static const maxStored = 500;

  final InboxReadStore _store;
  Set<String> _read = {};
  bool _loaded = false;

  bool isRead(InboxItem item) => _read.contains(item.id);

  int unreadCount(Iterable<InboxItem> items) =>
      items.where((i) => !isRead(i)).length;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      _read = {..._read, ...await _store.read()};
      notifyListeners();
    } on Exception catch (e) {
      debugPrint('Inbox read state unavailable: $e');
    }
  }

  Future<void> markRead(Iterable<InboxItem> items) async {
    final next = {..._read, for (final i in items) i.id};
    if (next.length == _read.length) return;
    final list = next.toList();
    _read = list.length > maxStored
        ? list.sublist(list.length - maxStored).toSet()
        : next;
    notifyListeners();
    try {
      await _store.write(_read);
    } on Exception catch (e) {
      debugPrint('Inbox read state not saved: $e');
    }
  }
}

class NotificationInboxScope
    extends InheritedNotifier<NotificationInboxController> {
  const NotificationInboxScope({
    super.key,
    required NotificationInboxController controller,
    required super.child,
  }) : super(notifier: controller);

  static NotificationInboxController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<NotificationInboxScope>()
      ?.notifier;
}
