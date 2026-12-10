import 'dart:async';

import 'package:drugtime_mobile/core/speech/speech_reader.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/widgets/read_aloud_button.dart';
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
  Future<void> stop() async {
    stopCalls++;
    finish();
  }

  void finish() {
    if (_current?.isCompleted == false) _current!.complete();
  }
}

Widget _host(Widget child) =>
    MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('has readable label and 48dp tap target', (tester) async {
    await tester.pumpWidget(
        _host(ReadAloudButton(text: 'x', reader: FakeSpeechReader())));

    expect(find.bySemanticsLabel('Nghe cảnh báo'), findsOneWidget);
    final size = tester.getSize(find.byKey(const Key('read_aloud_button')));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('tap speaks text, second tap stops', (tester) async {
    final reader = FakeSpeechReader();
    await tester
        .pumpWidget(_host(ReadAloudButton(text: 'Xin chào', reader: reader)));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    expect(reader.spoken, ['Xin chào']);
    expect(find.text('Dừng đọc'), findsOneWidget);

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    expect(reader.stopCalls, 1);
    expect(find.text('Nghe cảnh báo'), findsOneWidget);
  });

  testWidgets('returns to idle when speech finishes', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(ReadAloudButton(text: 'x', reader: reader)));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    reader.finish();
    await tester.pump();

    expect(find.text('Nghe cảnh báo'), findsOneWidget);
    expect(reader.stopCalls, 0);
  });

  testWidgets('stops on dispose while speaking', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(ReadAloudButton(text: 'x', reader: reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    await tester.pumpWidget(_host(const SizedBox()));

    expect(reader.stopCalls, 1);
  });

  testWidgets('stops when app is paused', (tester) async {
    final reader = FakeSpeechReader();
    await tester.pumpWidget(_host(ReadAloudButton(text: 'x', reader: reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(reader.stopCalls, 1);
    expect(find.text('Nghe cảnh báo'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('shows message when Vietnamese voice is missing', (tester) async {
    await tester.pumpWidget(_host(ReadAloudButton(
        text: 'x',
        reader: FakeSpeechReader(failure: SpeechFailure.voiceMissing))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.text(ReadAloudButton.unavailableMessage), findsOneWidget);
    expect(find.text('Nghe cảnh báo'), findsOneWidget);
  });

  testWidgets('shows retry message on engine error', (tester) async {
    await tester.pumpWidget(_host(ReadAloudButton(
        text: 'x',
        reader: FakeSpeechReader(failure: SpeechFailure.engineError))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.text(ReadAloudButton.engineErrorMessage), findsOneWidget);
    expect(find.text(ReadAloudButton.unavailableMessage), findsNothing);
    expect(find.text('Nghe cảnh báo'), findsOneWidget);
  });

  testWidgets('unexpected error shows retry message', (tester) async {
    await tester.pumpWidget(_host(ReadAloudButton(
        text: 'x', reader: FakeSpeechReader(unexpectedError: true))));

    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(ReadAloudButton.engineErrorMessage), findsOneWidget);
    expect(find.text('Nghe cảnh báo'), findsOneWidget);
  });

  testWidgets('error message clears on next tap', (tester) async {
    final reader = FakeSpeechReader(failure: SpeechFailure.engineError);
    await tester.pumpWidget(_host(ReadAloudButton(text: 'x', reader: reader)));
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();
    expect(find.byKey(const Key('read_aloud_error')), findsOneWidget);

    reader.failure = null;
    await tester.tap(find.byKey(const Key('read_aloud_button')));
    await tester.pump();

    expect(find.byKey(const Key('read_aloud_error')), findsNothing);
  });
}
