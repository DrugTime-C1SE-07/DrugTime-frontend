import 'dart:async';

import 'package:drugtime_mobile/core/speech/speech_reader.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/widgets/read_aloud_button.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/widgets/interaction_warning_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Đọc "kéo dài" cho tới khi bị stop hoặc [finish].
class FakeSpeechReader implements SpeechReader {
  FakeSpeechReader({this.failure, this.unexpectedError = false});

  /// Có thì `speak` ném [SpeechException] với lý do này.
  SpeechFailure? failure;

  /// `speak` ném lỗi ngoài hợp đồng (không phải [SpeechException]).
  final bool unexpectedError;
  final spoken = <String>[];
  int stopCalls = 0;
  int warmUpCalls = 0;
  Completer<void>? _current;

  @override
  Future<void> speak(String text) {
    if (failure != null) return Future.error(SpeechException(failure!));
    if (unexpectedError) {
      return Future.error(StateError('plugin returned junk'));
    }
    spoken.add(text);
    _current = Completer<void>();
    return _current!.future;
  }

  @override
  Future<void> warmUp() async => warmUpCalls++;

  @override
  Future<void> stop() async {
    stopCalls++;
    finish();
  }

  void finish() {
    if (_current?.isCompleted == false) _current!.complete();
  }
}

Widget _banner(SpeechReader reader, {String text = 'x'}) => ReadAloudBanner(
      text: text,
      reader: reader,
      title: 'CẢNH BÁO',
      icon: Icons.warning,
      backgroundColor: Colors.red.shade50,
      foregroundColor: Colors.red,
    );

Widget _host(Widget child, {bool disableAnimations = false}) => MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: c!,
      ),
      home: Scaffold(body: Center(child: child)),
    );

double _scale(WidgetTester tester) => tester
    .widget<ScaleTransition>(find
        .ancestor(
            of: find.byKey(const Key('read_aloud_button')),
            matching: find.byType(ScaleTransition))
        .first)
    .scale
    .value;

void main() {
  for (final insufficient in [false, true]) {
    testWidgets(
        'full-screen warning keeps read-aloud (insufficient: $insufficient)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final reader = FakeSpeechReader();
      final result = InteractionCheckResult(
        status: insufficient
            ? InteractionCheckStatus.insufficientData
            : InteractionCheckStatus.found,
        interactions: insufficient
            ? const []
            : const [
                InteractionFinding(
                  ingredientAId: 1,
                  ingredientAName: 'Hoạt chất A',
                  ingredientBName: 'Hoạt chất B',
                  severityLevel: 2,
                  interactionType: 't',
                  handlingType: 'h',
                  description: 'Nguy cơ mẫu',
                  warningMessage: 'Khuyến nghị mẫu',
                  source: 'Nguồn mẫu',
                ),
              ],
      );
      bool? decision = true;
      await tester.pumpWidget(_host(
        Builder(builder: (context) {
          return TextButton(
            onPressed: () async {
              decision = await (insufficient
                  ? showInsufficientDataDialog(context, result,
                      fullScreen: true, speechReader: reader)
                  : showInteractionWarningDialog(context, result,
                      fullScreen: true, speechReader: reader));
            },
            child: const Text('Open warning'),
          );
        }),
        disableAnimations: true,
      ));
      await tester.tap(find.text('Open warning'));
      await tester.pumpAndSettle();
      final banner =
          tester.widget<ReadAloudBanner>(find.byType(ReadAloudBanner));
      expect(banner.titleStyle?.fontSize, greaterThanOrEqualTo(18));
      expect(banner.errorStyle?.fontSize, greaterThanOrEqualTo(18));
      await tester.tap(find.byKey(const Key('read_aloud_button')));
      await tester.pump();
      expect(reader.spoken.single,
          contains(insufficient ? 'Chưa đủ dữ liệu' : 'Nguy cơ mẫu'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(reader.stopCalls, 1);
      expect(decision, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('speaker icon sits in banner with label and 48dp target',
      (tester) async {
    await tester.pumpWidget(_host(_banner(FakeSpeechReader())));

    expect(find.text('CẢNH BÁO'), findsOneWidget);
    expect(find.byTooltip('Nghe cảnh báo'), findsOneWidget);
    final size = tester.getSize(find.byKey(const Key('read_aloud_button')));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
  });

  testWidgets('warms the engine once when shown', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));

    expect(reader.warmUpCalls, 1);
    expect(reader.spoken, isEmpty);
  });

  testWidgets('tap speaks; tapping again while speaking does not stop',
      (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader, text: 'Xin chào')));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(reader.spoken, ['Xin chào']);
    expect(reader.stopCalls, 0);
  });

  testWidgets('icon pulses while speaking and rests when done', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));
    expect(_scale(tester), 1.0);

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(_scale(tester), greaterThan(1.0));
    expect(_scale(tester), lessThanOrEqualTo(1.2));

    reader.finish();
    await tester.pump();
    expect(_scale(tester), 1.0);
  });

  testWidgets('no pulse when system animations are disabled', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader), disableAnimations: true));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(_scale(tester), 1.0);
    expect(reader.spoken, ['x']);
  });

  testWidgets('can listen again after speech finishes', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    reader.finish();
    await tester.pump();
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(reader.spoken, ['x', 'x']);
    expect(reader.stopCalls, 0);
  });

  testWidgets('stops on dispose while speaking', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    await tester.pumpWidget(_host(const SizedBox()));

    expect(reader.stopCalls, 1);
  });

  testWidgets('stops when app is paused', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(reader.stopCalls, 1);
    expect(_scale(tester), 1.0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('shows message when Vietnamese voice is missing', (tester) async {
    await tester.pumpWidget(
        _host(_banner(FakeSpeechReader(failure: SpeechFailure.voiceMissing))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.text(ReadAloudBanner.unavailableMessage), findsOneWidget);
  });

  testWidgets('shows retry message on engine error', (tester) async {
    await tester.pumpWidget(
        _host(_banner(FakeSpeechReader(failure: SpeechFailure.engineError))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.text(ReadAloudBanner.engineErrorMessage), findsOneWidget);
    expect(find.text(ReadAloudBanner.unavailableMessage), findsNothing);
  });

  testWidgets('unexpected error shows retry message', (tester) async {
    await tester
        .pumpWidget(_host(_banner(FakeSpeechReader(unexpectedError: true))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(ReadAloudBanner.engineErrorMessage), findsOneWidget);
  });

  testWidgets('error message clears on next tap', (tester) async {
    final reader = FakeSpeechReader(failure: SpeechFailure.engineError);
    await tester.pumpWidget(_host(_banner(reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    expect(find.byKey(const Key('read_aloud_error')), findsOneWidget);

    reader.failure = null;
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.byKey(const Key('read_aloud_error')), findsNothing);
  });

  testWidgets('returns to idle when engine never finishes', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(_banner(reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    await tester.pump(const Duration(seconds: 91));

    expect(reader.stopCalls, 1);
    expect(_scale(tester), 1.0);
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    expect(reader.spoken, ['x', 'x']);
  });

  testWidgets('warning dialog keeps speaker in banner at 320dp',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final reader = FakeSpeechReader();
    const result = InteractionCheckResult(
      status: InteractionCheckStatus.found,
      interactions: [
        InteractionFinding(
          ingredientAId: 1,
          ingredientAName: 'Gemfibrozil',
          ingredientBName: 'Cerivastatin',
          medicationAName: 'Lopid',
          medicationBName: 'Lipobay',
          severityLevel: 4,
          interactionType: 't',
          handlingType: 'h',
          description: 'd',
          warningMessage: 'w',
          source: 's',
        ),
      ],
    );

    await tester.pumpWidget(
        _host(InteractionWarningDialog(result: result, speechReader: reader)));

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
          of: find.byType(ReadAloudBanner),
          matching: find.byKey(const Key('read_aloud_button'))),
      findsOneWidget,
    );
    expect(find.text('Nghe cảnh báo'), findsNothing);
  });
}
