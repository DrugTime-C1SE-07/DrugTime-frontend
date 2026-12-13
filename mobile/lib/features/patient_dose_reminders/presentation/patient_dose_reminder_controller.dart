import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../../../core/storage/local_db/client_uuid.dart';

import '../../../core/api/api_exception.dart';
import '../data/patient_dose_reminder_repository.dart';

/// Lý do người thân không thể nhắc lần uống này (ngoài cooldown, xem [PatientDoseReminderController.wait]).
enum ReminderBlockKind { notOpen, closed, limitReached }

class ReminderBlock {
  const ReminderBlock(this.kind, {this.opensAt});
  final ReminderBlockKind kind;

  /// Chỉ có với [ReminderBlockKind.notOpen]: thời điểm bắt đầu được nhắc (UTC).
  final DateTime? opensAt;
}

class PatientDoseReminderController extends ChangeNotifier {
  PatientDoseReminderController(this.repository,
      {this.onDenied, DateTime Function()? clock})
      : clock = clock ?? DateTime.now;
  final PatientDoseReminderRepository repository;
  final void Function(String)? onDenied;
  final DateTime Function() clock;
  int _revision = 0;
  String? _patientId;
  bool _disposed = false;
  final _commands = <OccurrenceKey, String>{};
  final _receipts = <OccurrenceKey, ReminderReceipt?>{};
  final _busy = <OccurrenceKey>{};
  final _retryAt = <OccurrenceKey, DateTime>{};
  final _messages = <OccurrenceKey, String>{};
  final _states = <OccurrenceKey, ReminderState>{};
  final _blocks = <OccurrenceKey, ReminderBlock>{};

  void select(String? patientId) {
    _revision++;
    _patientId = patientId;
    _commands.clear();
    _receipts.clear();
    _states.clear();
    _blocks.clear();
    _busy.clear();
    _messages.clear();
    _retryAt.clear();
    if (!_disposed) notifyListeners();
  }

  bool busy(OccurrenceKey key) => _busy.contains(key);
  ReminderReceipt? receipt(OccurrenceKey key) => _receipts[key];
  String? message(OccurrenceKey key) => _messages[key];
  Duration wait(OccurrenceKey key) {
    final at = _retryAt[key] ?? _receipts[key]?.nextAllowedAt;
    if (at == null) return Duration.zero;
    final value = at.difference(clock().toUtc());
    return value.isNegative ? Duration.zero : value;
  }

  /// Server là nơi quyết định cuối; đây chỉ để tắt nút và giải thích trước khi bấm.
  /// Thứ tự giống server: cửa sổ nhắc trước, rồi hạn mức.
  ReminderBlock? blocked(OccurrenceKey key) {
    final known = _blocks[key];
    if (known != null) return known;
    final state = _states[key];
    if (state == null) return null;
    final now = clock().toUtc();
    if (now.isBefore(state.windowStart)) {
      return ReminderBlock(ReminderBlockKind.notOpen,
          opensAt: state.windowStart);
    }
    if (now.isAfter(state.windowEnd)) {
      return const ReminderBlock(ReminderBlockKind.closed);
    }
    if (state.remaining <= 0) {
      return const ReminderBlock(ReminderBlockKind.limitReached);
    }
    return null;
  }

  Future<void> loadStatus(OccurrenceKey key) => _run(key, sending: false);
  Future<void> send(OccurrenceKey key) => _run(key, sending: true);

  Future<void> _run(OccurrenceKey key, {required bool sending}) async {
    final patient = _patientId, revision = _revision;
    if (patient == null || _disposed || !_busy.add(key)) return;
    notifyListeners();
    bool current() =>
        !_disposed && revision == _revision && patient == _patientId;
    try {
      if (!sending || !_receipts.containsKey(key)) {
        final status = await repository.status(patient, key);
        if (!current()) return;
        _receipts[key] = status.last;
        _states[key] = status;
        _blocks.remove(key);
      }
      if (sending && wait(key) == Duration.zero && blocked(key) == null) {
        final uuid = _commands.putIfAbsent(key, createClientUuid);
        final receipt = await repository.send(patient, key, uuid);
        if (!current()) return;
        _receipts[key] = receipt;
        _commands.remove(key);
        final state = _states[key];
        if (state != null) {
          _states[key] = ReminderState(
              last: receipt,
              sent: state.sent + 1,
              remaining: state.remaining > 0 ? state.remaining - 1 : 0,
              max: state.max,
              windowStart: state.windowStart,
              windowEnd: state.windowEnd);
        }
        _messages[key] = 'Đã gửi yêu cầu nhắc';
      }
    } on ApiException catch (error) {
      if (!current()) return;
      if (error.statusCode == 403) {
        onDenied?.call(patient);
        return;
      }
      final block = _blockFor(error);
      if (block != null) {
        // Không phải cooldown: không đếm ngược 600 giây, giữ receipt đã có.
        _commands.remove(key);
        _blocks[key] = block;
        _messages[key] = switch (block.kind) {
          ReminderBlockKind.notOpen => 'Chưa tới thời gian nhắc.',
          ReminderBlockKind.closed =>
            'Đã qua thời gian nhắc. Liều được ghi nhận trong lịch sử.',
          ReminderBlockKind.limitReached => 'Đã nhắc đủ số lần cho liều này.',
        };
        return;
      }
      if (error.statusCode == 429) {
        _retryAt[key] = clock()
            .toUtc()
            .add(error.retryAfter ?? const Duration(seconds: 600));
        _commands.remove(key);
      }
      if (error.statusCode == 409 || error.statusCode == 422) {
        _commands.remove(key);
        _receipts.remove(key);
      }
      _messages[key] = switch (error.statusCode) {
        409 => 'Liều đã thay đổi. Hãy tải lại dữ liệu.',
        422 => 'Lần uống này hiện không thể gửi nhắc.',
        429 => 'Chưa đến thời gian nhắc lại.',
        _ => 'Chưa xác nhận được yêu cầu. Bạn có thể thử lại.',
      };
    } on FormatException {
      if (current()) {
        _messages[key] = 'Dữ liệu lời nhắc không hợp lệ. Hãy thử lại.';
      }
    } on TypeError {
      if (current()) {
        _messages[key] = 'Dữ liệu lời nhắc không hợp lệ. Hãy thử lại.';
      }
    } finally {
      if (current()) {
        _busy.remove(key);
        notifyListeners();
      }
    }
  }

  ReminderBlock? _blockFor(ApiException error) {
    final String? detail;
    try {
      final body = jsonDecode(error.message);
      detail = body is Map<String, dynamic> && body['detail'] is String
          ? body['detail'] as String
          : null;
    } on FormatException {
      return null;
    }
    return switch ((error.statusCode, detail)) {
      (422, 'reminder_window_not_open') =>
        const ReminderBlock(ReminderBlockKind.notOpen),
      (422, 'reminder_window_closed') =>
        const ReminderBlock(ReminderBlockKind.closed),
      (429, 'reminder_limit_reached') =>
        const ReminderBlock(ReminderBlockKind.limitReached),
      _ => null,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }
}
