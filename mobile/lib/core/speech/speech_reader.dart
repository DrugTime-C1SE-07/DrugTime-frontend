import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum SpeechFailure {
  /// Máy không có giọng `vi-VN`.
  voiceMissing,

  /// Engine đọc lỗi hoặc trả kết quả lạ.
  engineError,
}

class SpeechException implements Exception {
  const SpeechException(this.reason, [this.cause]);
  final SpeechFailure reason;
  final Object? cause;

  @override
  String toString() => 'SpeechException($reason, $cause)';
}

/// Đọc to văn bản tiếng Việt bằng engine của hệ điều hành.
abstract class SpeechReader {
  /// Hoàn tất khi đọc xong hoặc khi [stop] được gọi, trên mọi nền tảng.
  /// Ném [SpeechException] khi không đọc được.
  Future<void> speak(String text);

  Future<void> stop();

  /// Chuẩn bị engine trước để lần [speak] đầu nói ngay, không khựng.
  /// Không ném lỗi; lỗi (vd. thiếu giọng) sẽ báo ở [speak].
  Future<void> warmUp();
}

class FlutterTtsSpeechReader implements SpeechReader {
  FlutterTtsSpeechReader({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  static const _language = 'vi-VN';

  /// Chậm hơn mặc định cho người lớn tuổi. Thang khác nhau: Android 1.0 là
  /// tốc độ thường, iOS 0.5 là tốc độ thường.
  static const _androidRate = 0.8;
  static const _iosRate = 0.42;

  /// Plugin trả 1 khi đọc xong, 0 khi lỗi hoặc bị dừng (Android).
  static const _speakFailed = 0;

  final FlutterTts _tts;
  Future<void>? _configuring;

  /// Tăng mỗi lần [stop]; lượt đọc thấy số này đổi thì coi như đã bị dừng.
  int _generation = 0;
  Completer<void>? _pending;

  @override
  Future<void> speak(String text) {
    final generation = _generation;
    final done = Completer<void>();
    _pending = done;
    _run(text, generation, done);
    // iOS không trả kết quả cho speak khi bị stop, nên không chờ thẳng plugin.
    return done.future;
  }

  Future<void> _run(String text, int generation, Completer<void> done) async {
    try {
      await _configure();
      if (generation != _generation) return _complete(done);
      final result = await _tts.speak(text);
      if (generation == _generation && result == _speakFailed) {
        throw const SpeechException(
            SpeechFailure.engineError, 'speak returned 0');
      }
      _complete(done);
    } on SpeechException catch (e) {
      _fail(done, e);
    } catch (e) {
      _fail(done, SpeechException(SpeechFailure.engineError, e));
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    final pending = _pending;
    if (pending != null) _complete(pending);
    try {
      await _tts.stop();
    } catch (e) {
      // Không dừng được thì cũng không còn gì để làm; lượt đọc đã được đánh dấu dừng.
      debugPrint('FlutterTtsSpeechReader.stop failed: $e');
    }
  }

  void _complete(Completer<void> done) {
    if (!done.isCompleted) done.complete();
  }

  void _fail(Completer<void> done, SpeechException error) {
    if (!done.isCompleted) done.completeError(error);
  }

  @override
  Future<void> warmUp() async {
    try {
      await _configure();
    } catch (e) {
      debugPrint('FlutterTtsSpeechReader.warmUp failed: $e');
    }
  }

  /// Dùng chung một lượt cấu hình cho warmUp và speak; lỗi thì cho thử lại.
  Future<void> _configure() {
    final run = _configuring ??= _configureOnce();
    return run.catchError((Object e) {
      _configuring = null;
      throw e;
    });
  }

  Future<void> _configureOnce() async {
    final available = await _tts.isLanguageAvailable(_language);
    if (available != true) {
      throw const SpeechException(SpeechFailure.voiceMissing);
    }
    await _tts.setLanguage(_language);
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    await _tts.setSpeechRate(isIos ? _iosRate : _androidRate);
    if (isIos) {
      // Vẫn đọc khi máy đang gạt im lặng; người dùng đã chủ động bấm loa.
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.duckOthers]);
    }
    await _tts.awaitSpeakCompletion(true);
  }
}
