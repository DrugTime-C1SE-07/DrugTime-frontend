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

  /// Chậm hơn mặc định cho người lớn tuổi. flutter_tts 4.x nhân tốc độ Android
  /// với 2 (FlutterTtsPlugin.kt), nên ở cả hai nền tảng 0.5 là tốc độ thường.
  static const _androidRate = 0.45;
  static const _iosRate = 0.40;

  /// Giọng trầm hơn một chút cho người nghe kém tần số cao.
  static const _pitch = 0.93;

  /// Engine của Google đọc tiếng Việt rõ hơn engine của hãng máy.
  static const _googleEngine = 'com.google.android.tts';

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
      final result = await _tts.speak(normalizeForSpeech(text));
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
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Đổi engine tạo lại TextToSpeech nên phải làm trước mọi cấu hình khác.
      await _useGoogleEngine();
    }
    final available = await _tts.isLanguageAvailable(_language);
    if (available != true) {
      throw const SpeechException(SpeechFailure.voiceMissing);
    }
    await _tts.setLanguage(_language);
    await _tts.setSpeechRate(isIos ? _iosRate : _androidRate);
    await _tts.setPitch(_pitch);
    if (isIos) {
      // Vẫn đọc khi máy đang gạt im lặng; người dùng đã chủ động bấm loa.
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.duckOthers]);
    }
    await _tts.awaitSpeakCompletion(true);
  }

  /// Máy không có engine Google, hoặc không dò được, thì giữ engine mặc định.
  Future<void> _useGoogleEngine() async {
    try {
      final engines = await _tts.getEngines;
      if (engines is Iterable && engines.contains(_googleEngine)) {
        await _tts.setEngine(_googleEngine);
      }
    } catch (e) {
      debugPrint('FlutterTtsSpeechReader: keep default engine: $e');
    }
  }
}

/// Chuẩn hóa văn bản trước khi đọc: dấu chấm làm engine ngắt nghỉ giữa các ý,
/// còn `:` `-` `/` `;` thì engine đọc liền. Giờ đọc "8 giờ 30", đơn vị tách khỏi số.
String normalizeForSpeech(String text) {
  var s = text
      .replaceAllMapped(RegExp(r'\b(\d{1,2}):(\d{2})\b'), (m) {
        final minutes = int.parse(m[2]!);
        return minutes == 0
            ? '${int.parse(m[1]!)} giờ'
            : '${int.parse(m[1]!)} giờ ${m[2]}';
      })
      .replaceAllMapped(RegExp(r'(\d)([A-Za-zµ]+)'), (m) => '${m[1]} ${m[2]}')
      .replaceAll(RegExp(r'\s+[-–—/]\s+'), '. ')
      .replaceAll(RegExp(r'[:;\n]'), '. ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'(\s*\.)+'), '.')
      .replaceAll(RegExp(r'\.(?=[^\s\d.])'), '. ');
  s = s.trim();
  return s.endsWith('.') && !text.trim().endsWith('.')
      ? s.substring(0, s.length - 1)
      : s;
}
