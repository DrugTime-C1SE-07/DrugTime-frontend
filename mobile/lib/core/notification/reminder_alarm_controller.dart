import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:drugtime_mobile/core/notification/reminder_sound.dart';
import 'package:drugtime_mobile/core/notification/reminder_sound_native.dart';

/// Điều phối vòng đời chuông báo thức lặp và rung trên màn nhắc thuốc toàn màn hình.
///
/// - Chỉ khởi chạy tối đa một lần cho mỗi phiên mở màn nhắc ([start] idempotent),
///   tránh phát lại khi người dùng mở khóa từ `LockscreenPrivacyGate` vào màn chi tiết.
/// - Bỏ qua lời nhắc thủ công từ người thân (`isManualCaregiverReminder == true`, AC8).
/// - Tự động dừng sau [maxDuration] (mặc định 5 phút) mà không đóng màn hình và
///   không tự ghi nhận liều hay hủy lượt nhắc lại +10 phút (AC3, QD-20).
/// - Khi phát âm đã chọn gặp lỗi (ví dụ file tùy chỉnh bị xóa), tự động fallback
///   sang [ReminderSounds.fallback] mà không làm crash màn nhắc (AC7).
class ReminderAlarmController {
  ReminderAlarmController({
    required ReminderSoundNative native,
    required ReminderSound Function() soundProvider,
    required bool Function() vibrateProvider,
    Duration maxDuration = defaultMaxDuration,
    void Function(String message)? onLog,
  })  : _native = native,
        _soundProvider = soundProvider,
        _vibrateProvider = vibrateProvider,
        _maxDuration = maxDuration,
        _onLog = onLog ?? debugPrint;

  static const Duration defaultMaxDuration = Duration(minutes: 5);

  final ReminderSoundNative _native;
  final ReminderSound Function() _soundProvider;
  final bool Function() _vibrateProvider;
  final Duration _maxDuration;
  final void Function(String message) _onLog;

  bool _started = false;
  bool _ringing = false;
  Timer? _autoStopTimer;

  bool get hasStarted => _started;
  bool get isRinging => _ringing;

  /// Bắt đầu phát lặp âm thanh và/hoặc rung cho phiên màn nhắc hiện tại.
  Future<void> start({bool isManualCaregiverReminder = false}) async {
    if (isManualCaregiverReminder || _started) return;
    _started = true;

    final sound = _soundProvider();
    final vibrate = _vibrateProvider();
    if (!sound.playsSound && !vibrate) return;

    _ringing = true;
    _autoStopTimer = Timer(_maxDuration, () {
      unawaited(stop());
    });

    try {
      await _native.startAlarm(
        sound: sound,
        vibrate: vibrate,
        maxDuration: _maxDuration,
      );
    } on Object catch (e) {
      _onLog('[ReminderAlarm] start failed for ${sound.id}: $e');
      if (sound.playsSound && sound.id != ReminderSounds.fallback.id) {
        try {
          await _native.startAlarm(
            sound: ReminderSounds.fallback,
            vibrate: vibrate,
            maxDuration: _maxDuration,
          );
          return;
        } on Object catch (fallbackError) {
          _onLog('[ReminderAlarm] fallback start failed: $fallbackError');
        }
      }
      _autoStopTimer?.cancel();
      _autoStopTimer = null;
      _ringing = false;
    }
  }

  /// Dừng ngay âm thanh lặp, rung và hủy bộ đếm 5 phút (idempotent).
  Future<void> stop() async {
    _autoStopTimer?.cancel();
    _autoStopTimer = null;
    if (!_ringing) return;
    _ringing = false;
    try {
      await _native.stopAlarm();
    } on Object catch (e) {
      _onLog('[ReminderAlarm] stop failed: $e');
    }
  }

  void dispose() {
    unawaited(stop());
  }
}
