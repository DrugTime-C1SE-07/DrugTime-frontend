import 'dart:async';

import 'package:drugtime_mobile/core/speech/speech_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kênh `flutter_tts` giả, mô phỏng plugin Android/iOS.
class _FakeTtsChannel {
  _FakeTtsChannel() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, _handle);
  }

  static const _channel = MethodChannel('flutter_tts');

  final calls = <String>[];

  /// Null thì trả `true` ngay; có thì chờ test hoàn tất (cấu hình chậm).
  Completer<bool>? languageAvailable;
  bool hasVietnamese = true;
  bool rateThrows = false;
  bool enginesThrow = false;
  List<String> engines = ['com.google.android.tts', 'com.vendor.tts'];
  final args = <String, Object?>{};

  /// `1`/`0`: trả ngay. Null: không trả cho tới khi bị stop (iOS) hoặc test gọi [finishSpeak].
  int? speakResult = 1;

  /// Android trả `0` cho `speak` đang chờ khi bị stop; iOS không trả gì.
  bool stopAnswersSpeak = true;

  Completer<int>? _pendingSpeak;

  void finishSpeak(int result) => _pendingSpeak?.complete(result);

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    args[call.method] = call.arguments;
    switch (call.method) {
      case 'getEngines':
        if (enginesThrow) throw PlatformException(code: 'e');
        return engines;
      case 'isLanguageAvailable':
        return languageAvailable?.future ?? hasVietnamese;
      case 'setSpeechRate':
        if (rateThrows) throw PlatformException(code: 'rate', message: 'boom');
        return 1;
      case 'speak':
        if (speakResult != null) return speakResult;
        _pendingSpeak = Completer<int>();
        return _pendingSpeak!.future;
      case 'stop':
        if (stopAnswersSpeak && _pendingSpeak?.isCompleted == false) {
          _pendingSpeak!.complete(0);
        }
        return 1;
      default:
        return 1;
    }
  }

  void dispose() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeTtsChannel channel;
  late FlutterTtsSpeechReader reader;

  setUp(() {
    channel = _FakeTtsChannel();
    reader = FlutterTtsSpeechReader();
  });
  tearDown(() => channel.dispose());

  test('warmUp configures once; speak afterwards does not reconfigure',
      () async {
    await reader.warmUp();
    await reader.speak('Xin chào');

    expect(channel.calls.where((c) => c == 'isLanguageAvailable').length, 1);
    expect(channel.calls, contains('speak'));
  });

  test('warmUp swallows missing voice; speak still reports it', () async {
    channel.hasVietnamese = false;

    await reader.warmUp();

    expect(() => reader.speak('x'), throwsA(isA<SpeechException>()));
  });

  test('android: slow rate, lower pitch, Google engine before language',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await reader.warmUp();

    expect(channel.args['setSpeechRate'], 0.45);
    expect(channel.args['setPitch'], 0.93);
    expect(channel.args['setEngine'], 'com.google.android.tts');
    expect(channel.calls.indexOf('setEngine'),
        lessThan(channel.calls.indexOf('setLanguage')));
  });

  test('android: keeps default engine when Google TTS is not installed',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    channel.engines = ['com.vendor.tts'];

    await reader.speak('x');

    expect(channel.calls, isNot(contains('setEngine')));
    expect(channel.calls, contains('speak'));
  });

  test('android: engine lookup failure does not block speaking', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    channel.enginesThrow = true;

    await reader.speak('x');

    expect(channel.calls, contains('speak'));
  });

  test('ios: slow rate, lower pitch, no engine call', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await reader.warmUp();

    expect(channel.args['setSpeechRate'], 0.40);
    expect(channel.args['setPitch'], 0.93);
    expect(channel.calls, isNot(contains('setEngine')));
    expect(channel.calls, isNot(contains('getEngines')));
  });

  test('speak sends normalized text to the engine', () async {
    await reader.speak('Mức độ: Nghiêm trọng - Cân nhắc');

    expect(channel.args['speak'], 'Mức độ. Nghiêm trọng. Cân nhắc');
  });

  group('normalizeForSpeech', () {
    test('turns colon, dash, slash, semicolon and newline into periods', () {
      expect(normalizeForSpeech('A: B - C / D; E\nF'), 'A. B. C. D. E. F');
    });

    test('reads clock times and keeps dose units apart from numbers', () {
      expect(normalizeForSpeech('Lúc 08:30 uống 500mg'),
          'Lúc 8 giờ 30 uống 500 mg');
      expect(normalizeForSpeech('Lúc 14:00'), 'Lúc 14 giờ');
    });

    test('collapses repeated stops and spaces, trims', () {
      expect(normalizeForSpeech('  A..  B. .C  '), 'A. B. C');
    });

    test('keeps hyphens inside words and decimals', () {
      expect(normalizeForSpeech('Co-trimoxazol 0.5 g'), 'Co-trimoxazol 0.5 g');
    });
  });

  test('speaks Vietnamese text after configuring', () async {
    await reader.speak('Xin chào');

    expect(channel.calls, containsAllInOrder(['setLanguage', 'speak']));
  });

  test('stop during slow configure never calls plugin speak', () async {
    channel.languageAvailable = Completer<bool>();

    final speaking = reader.speak('Lopid và Lipobay');
    await Future<void>.delayed(Duration.zero);
    await reader.stop();
    channel.languageAvailable!.complete(true);
    await speaking;

    expect(channel.calls, isNot(contains('speak')));
  });

  test('speak completes after stop even if plugin never answers (iOS)',
      () async {
    channel
      ..speakResult = null
      ..stopAnswersSpeak = false;

    final speaking = reader.speak('x');
    await Future<void>.delayed(Duration.zero);
    await reader.stop();

    await expectLater(speaking.timeout(const Duration(seconds: 1)), completes);
  });

  test('result 0 after stop completes normally (Android)', () async {
    channel.speakResult = null;

    final speaking = reader.speak('x');
    await Future<void>.delayed(Duration.zero);
    await reader.stop();

    await expectLater(speaking, completes);
  });

  test('plugin result 0 without stop throws engineError', () async {
    channel.speakResult = 0;

    await expectLater(
      reader.speak('x'),
      throwsA(isA<SpeechException>()
          .having((e) => e.reason, 'reason', SpeechFailure.engineError)),
    );
  });

  test('missing vi-VN voice throws voiceMissing', () async {
    channel.hasVietnamese = false;

    await expectLater(
      reader.speak('x'),
      throwsA(isA<SpeechException>()
          .having((e) => e.reason, 'reason', SpeechFailure.voiceMissing)),
    );
    expect(channel.calls, isNot(contains('speak')));
  });

  test('configure PlatformException throws engineError', () async {
    channel.rateThrows = true;

    await expectLater(
      reader.speak('x'),
      throwsA(isA<SpeechException>()
          .having((e) => e.reason, 'reason', SpeechFailure.engineError)),
    );
  });

  test('can speak again after a stopped utterance', () async {
    channel.speakResult = null;
    final first = reader.speak('một');
    await Future<void>.delayed(Duration.zero);
    await reader.stop();
    await first;

    channel.speakResult = 1;
    await reader.speak('hai');

    expect(channel.calls.where((c) => c == 'speak'), hasLength(2));
  });
}
