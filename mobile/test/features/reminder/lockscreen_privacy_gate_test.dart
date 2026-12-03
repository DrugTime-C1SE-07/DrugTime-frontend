import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/core/platform/keyguard_service.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/features/reminder/domain/entities/dose_reminder.dart';
import 'package:drugtime_mobile/features/reminder/presentation/widgets/lockscreen_privacy_gate.dart';

import 'notification_navigation_flow_test.dart'
    show FakeTestDoseOutbox, FakeTestReminderScheduler;

class MockKeyguardPlatform implements KeyguardPlatform {
  bool isLocked = false;
  int isKeyguardLockedCallCount = 0;
  int requestDismissKeyguardCallCount = 0;
  bool dismissResult = true;

  @override
  Future<bool> isKeyguardLocked() async {
    isKeyguardLockedCallCount++;
    return isLocked;
  }

  @override
  Future<bool> requestDismissKeyguard() async {
    requestDismissKeyguardCallCount++;
    if (dismissResult) {
      isLocked = false;
    }
    return dismissResult;
  }

  int moveTaskToBackCallCount = 0;

  @override
  Future<void> moveTaskToBack() async => moveTaskToBackCallCount++;
}

class _Outbox extends FakeTestDoseOutbox {
  bool fail = false;

  @override
  Future<LocalDoseLog> enqueue({
    required int medicationScheduleId,
    required DateTime scheduledAt,
    required DateTime takenAt,
  }) {
    if (fail) throw StateError('db locked');
    return super.enqueue(
      medicationScheduleId: medicationScheduleId,
      scheduledAt: scheduledAt,
      takenAt: takenAt,
    );
  }
}

class _Scheduler extends FakeTestReminderScheduler {
  final cancelled = <int?>[];

  @override
  Future<void> cancelOccurrence({
    int? scheduleId,
    int? medicationScheduleId,
    required DateTime scheduledAt,
  }) async =>
      cancelled.add(medicationScheduleId ?? scheduleId);
}

final _at = DateTime.utc(2026, 12, 3, 1);

DoseReminderRouteArguments _args(
  _Outbox outbox,
  _Scheduler scheduler, {
  bool? initialLocked,
}) =>
    DoseReminderRouteArguments(
      group: DoseReminderGroup([
        for (final (id, name) in [(1, 'Amlodipine'), (2, 'Metformin')])
          DoseReminderItem(
            medicationScheduleId: id,
            scheduledAt: _at,
            medicationName: name,
            dosageText: '1 viên',
            instruction: 'Sau ăn',
          ),
      ]),
      outbox: outbox,
      scheduler: scheduler,
      clock: () => _at,
      initialLocked: initialLocked,
    );

/// Gate nằm trên một route khác, như màn nhắc mở trên Trang chủ.
Future<void> _pumpOverHome(WidgetTester tester, Widget gate) async {
  await tester.pumpWidget(MaterialApp(
      home: Builder(
    builder: (context) => TextButton(
      onPressed: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => gate)),
      child: const Text('home'),
    ),
  )));
  await tester.tap(find.text('home'));
  await tester.pumpAndSettle();
}

void main() {
  group('LockscreenPrivacyGate confirm while locked (AC4, AC4b, AC4c, AC1b)',
      () {
    testWidgets(
        'locked Đã uống confirms whole group and returns to lock screen',
        (tester) async {
      final keyguard = MockKeyguardPlatform()..isLocked = true;
      final outbox = _Outbox();
      final scheduler = _Scheduler();
      await _pumpOverHome(
        tester,
        LockscreenPrivacyGate(
          platform: keyguard,
          clock: () => _at,
          arguments: _args(outbox, scheduler),
          child: const Text('Amlodipine'),
        ),
      );

      await tester.tap(find.byKey(const Key('lockscreen_taken_button')));
      await tester.pump();

      expect(outbox.enqueued.map((e) => e['medicationScheduleId']), [1, 2]);
      expect(scheduler.cancelled, containsAll([1, 2]));
      expect(keyguard.requestDismissKeyguardCallCount, 0);
      expect(find.text('Đã ghi nhận. Giỏi lắm!'), findsOneWidget);
      expect(keyguard.moveTaskToBackCallCount, 0);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(keyguard.moveTaskToBackCallCount, 1);
      expect(find.byType(LockscreenPrivacyGate), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('locked view shows no medication name before or after confirm',
        (tester) async {
      final keyguard = MockKeyguardPlatform()..isLocked = true;
      await _pumpOverHome(
        tester,
        LockscreenPrivacyGate(
          platform: keyguard,
          clock: () => _at,
          arguments: _args(_Outbox(), _Scheduler()),
          child: const Text('Amlodipine'),
        ),
      );
      expect(find.textContaining('Amlodipine'), findsNothing);
      expect(find.textContaining('Metformin'), findsNothing);

      await tester.tap(find.byKey(const Key('lockscreen_taken_button')));
      await tester.pump();
      expect(find.textContaining('Amlodipine'), findsNothing);
      expect(find.textContaining('Metformin'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('failed write shows a generic error and stays on lock screen',
        (tester) async {
      final keyguard = MockKeyguardPlatform()..isLocked = true;
      await _pumpOverHome(
        tester,
        LockscreenPrivacyGate(
          platform: keyguard,
          clock: () => _at,
          arguments: _args(_Outbox()..fail = true, _Scheduler()),
          child: const Text('Amlodipine'),
        ),
      );

      await tester.tap(find.byKey(const Key('lockscreen_taken_button')));
      await tester.pumpAndSettle();

      expect(find.text('Chưa ghi nhận được. Hãy thử lại hoặc mở khóa máy.'),
          findsOneWidget);
      expect(keyguard.moveTaskToBackCallCount, 0);
      expect(find.byType(LockscreenPrivacyGate), findsOneWidget);
    });

    testWidgets('initialLocked skips the platform check and the spinner',
        (tester) async {
      final keyguard = MockKeyguardPlatform()..isLocked = true;
      await tester.pumpWidget(MaterialApp(
        home: LockscreenPrivacyGate(
          platform: keyguard,
          clock: () => _at,
          arguments: _args(_Outbox(), _Scheduler(), initialLocked: false),
          child: const Text('Amlodipine'),
        ),
      ));

      expect(find.text('Amlodipine'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(keyguard.isKeyguardLockedCallCount, 0);
    });

    testWidgets('waiting for the platform shows no spinner', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: LockscreenPrivacyGate(
          platform: MockKeyguardPlatform()..isLocked = true,
          clock: () => _at,
          child: const Text('Amlodipine'),
        ),
      ));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('LockscreenPrivacyGate (AC6, NT-02)', () {
    testWidgets('renders child directly when device is unlocked',
        (tester) async {
      final mockPlatform = MockKeyguardPlatform()..isLocked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: LockscreenPrivacyGate(
            platform: mockPlatform,
            child: const Text('Paracetamol 500mg - Sáng 1 viên'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsOneWidget);
      expect(find.text('Đến giờ uống thuốc'), findsNothing);
      expect(find.byKey(const Key('lockscreen_unlock_button')), findsNothing);
    });

    testWidgets(
        'shows Privacy Mask and hides child/medication details when device is locked',
        (tester) async {
      final mockPlatform = MockKeyguardPlatform()..isLocked = true;

      await tester.pumpWidget(
        MaterialApp(
          home: LockscreenPrivacyGate(
            platform: mockPlatform,
            child: const Text('Paracetamol 500mg - Sáng 1 viên'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Privacy mask NT-02
      expect(find.text('Đến giờ uống thuốc'), findsOneWidget);
      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsNothing);
      expect(find.byKey(const Key('lockscreen_unlock_button')), findsOneWidget);
    });

    testWidgets(
        'tapping unlock button calls requestDismissKeyguard and reveals child upon success',
        (tester) async {
      final mockPlatform = MockKeyguardPlatform()
        ..isLocked = true
        ..dismissResult = true;

      await tester.pumpWidget(
        MaterialApp(
          home: LockscreenPrivacyGate(
            platform: mockPlatform,
            child: const Text('Paracetamol 500mg - Sáng 1 viên'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đến giờ uống thuốc'), findsOneWidget);
      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsNothing);

      // Tap unlock button
      await tester.tap(find.byKey(const Key('lockscreen_unlock_button')));
      await tester.pumpAndSettle();

      expect(mockPlatform.requestDismissKeyguardCallCount, 1);
      // Device unlocked -> child revealed
      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsOneWidget);
      expect(find.text('Đến giờ uống thuốc'), findsNothing);
    });

    testWidgets(
        're-checks lock status when application resumes from background',
        (tester) async {
      final mockPlatform = MockKeyguardPlatform()..isLocked = true;

      await tester.pumpWidget(
        MaterialApp(
          home: LockscreenPrivacyGate(
            platform: mockPlatform,
            child: const Text('Paracetamol 500mg - Sáng 1 viên'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đến giờ uống thuốc'), findsOneWidget);
      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsNothing);

      // User unlocks device from outside, app is resumed
      mockPlatform.isLocked = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Paracetamol 500mg - Sáng 1 viên'), findsOneWidget);
      expect(find.text('Đến giờ uống thuốc'), findsNothing);
    });
  });
}
