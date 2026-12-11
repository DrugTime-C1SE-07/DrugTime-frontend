import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/consent/domain/entities/consent.dart';
import 'package:drugtime_mobile/features/home/presentation/home_schedule_controller.dart';
import 'package:drugtime_mobile/features/home/presentation/home_screen.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/adherence_history/adherence_history_test_helpers.dart';
import '../features/profile/profile_test_helpers.dart';
import '../support/inter_font.dart';

const _sizes = [Size(320, 568), Size(320, 640), Size(360, 640)];
const _tabs = ['Trang chủ', 'Thuốc', 'Lịch nhắc', 'Hồ sơ'];

/// Tên thuốc dài duy nhất được phép cắt (...) vì không thể biết trước độ dài.
const _clipAllowlist = <String>[];

Future<void> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthController(InMemoryAuthRepository(
    simulatedDelay: Duration.zero,
    initialSession: AuthSession(
      userId: 'one',
      accessToken: 'test',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
      profileComplete: true,
    ),
  ));
  addTearDown(auth.dispose);
  final history = FakeHistoryRepository()..medicationName = 'Agi-Tyfeferon 500';
  await tester.pumpWidget(DrugTimeApp(
    authController: auth,
    adherenceHistoryRepository: history,
    clock: () => historyNow,
    profileRepository: FakeProfileRepository(),
    medicationRepository: InMemoryMedicationRepository(),
    consentRepository: InMemoryConsentRepository(
        granted: {ConsentPurpose.terms, ConsentPurpose.healthData}),
  ));
  await tester.pumpAndSettle();
  expect(find.byType(AppShell), findsOneWidget);
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.byWidgetPredicate(
      (w) => w is NavigationDestination && w.label == label));
  await tester.pumpAndSettle();
}

/// Văn bản bị cắt bởi maxLines/ellipsis, trừ những chuỗi trong allowlist.
/// Lời chào ở đúng 360dp giữ 1 dòng + ellipsis theo `home_greeting_cta_test` (task trước),
/// nên chỉ cho phép cắt ở 360dp; dưới 360dp phải xuống 2 dòng.
List<String> _clipped(WidgetTester tester, Size size) => [
      for (final p
          in tester.renderObjectList<RenderParagraph>(find.byType(RichText)))
        if (p.didExceedMaxLines &&
            !_clipAllowlist.any(p.text.toPlainText().contains) &&
            !(size.width == 360 && p.text.toPlainText().startsWith('Chào')))
          p.text.toPlainText(),
    ];

/// Giữ nguyên `day` dựng sẵn: load() không có repo sẽ báo lỗi và không dựng liều.
class _StaticSchedule extends HomeScheduleController {
  _StaticSchedule(super.history, super.schedules, super.confirm,
      {required super.clock});
  @override
  Future<void> load() async {}
}

void main() {
  setUpAll(loadInterFont);

  for (final size in _sizes) {
    for (final tab in _tabs) {
      testWidgets('không cắt chữ ở tab $tab, ${size.width}x${size.height}',
          (tester) async {
        await _pumpApp(tester, size);
        await _openTab(tester, tab);
        if (tab == 'Lịch nhắc') {
          final c = AdherenceHistoryScope.read(
              tester.element(find.byKey(const Key('history-title'))));
          await c.selectDay(DateTime.utc(2026, 10, 19));
          await tester.pumpAndSettle();
          expect(find.textContaining('Agi-Tyfeferon 500'), findsWidgets);
          // Khung trên cuộn được (chữ lớn / màn thấp): ô tổng kết phải với tới được.
          await tester.ensureVisible(find.byKey(const Key('history-summary')));
          await tester.pumpAndSettle();
          final summary =
              tester.getRect(find.byKey(const Key('history-summary')));
          final pane =
              tester.getRect(find.byKey(const Key('history-top-pane')));
          expect(summary.bottom, lessThanOrEqualTo(pane.bottom + 0.5));
        }
        expect(tester.takeException(), isNull);
        expect(_clipped(tester, size), isEmpty);
      });
    }
  }

  testWidgets('AC2: liều đến giờ ở 320x568, nút xác nhận và giờ vẫn bấm được',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final confirmed = <int>[];
    final schedule = _StaticSchedule(null, null, (_, dose) async {
      confirmed.add(dose.scheduleId);
      return HomeConfirmation.synced;
    }, clock: () => DateTime.utc(2026, 11, 17, 0, 50))
      ..setAccess('p1', true)
      ..day = DateHistoryGroup(
        DateTime.utc(2026, 11, 17),
        const AdherenceSummary(
            total: 1,
            taken: 0,
            late: 0,
            missed: 0,
            pending: 1,
            counted: 1,
            rate: null),
        [
          HistoryDose(
            medicationId: 1,
            medicationName: 'Agi-Tyfeferon 500',
            scheduleId: 1,
            scheduledAt: DateTime.utc(2026, 11, 17, 1),
            takenAt: null,
            status: HistoryDoseStatus.pending,
            statusSource: 'test',
          ),
        ],
      );
    addTearDown(schedule.dispose);
    final profile = ProfileController(FakeProfileRepository());
    addTearDown(profile.dispose);
    await tester.pumpWidget(ProfileScope(
      controller: profile,
      child: MaterialApp(
        home: Scaffold(
          body: HomeScheduleScope(
            controller: schedule,
            child: HomeScreen(active: true, onFamily: () {}, onSchedule: () {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final time = find.textContaining('08:00');
    await tester.ensureVisible(time.first);
    expect(time, findsWidgets);
    final button = find.widgetWithText(FilledButton, 'Đã uống');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(confirmed, [1]);
    expect(tester.takeException(), isNull);
  });

  // Viên chọn của thanh điều hướng không được đè lên icon của tab khác.
  for (final size in _sizes) {
    for (final tab in _tabs) {
      testWidgets('viên chọn $tab không đè icon tab khác, ${size.width}',
          (tester) async {
        await _pumpApp(tester, size);
        await _openTab(tester, tab);
        final pill = tester.getRect(find.byKey(ValueKey('selected-nav-$tab')));
        final label =
            tester.getRect(find.byKey(ValueKey('selected-nav-label-$tab')));
        expect(pill.left, lessThanOrEqualTo(label.left + 0.5));
        expect(pill.right, greaterThanOrEqualTo(label.right - 0.5));
        for (var i = 0; i < _tabs.length; i++) {
          final slot = find.byKey(ValueKey('nav-slot-icon-$i'));
          if (slot.evaluate().isEmpty) continue;
          final opacity = tester.widget<Opacity>(slot).opacity;
          if (opacity < .5) continue; // icon đã ẩn dưới viên chọn
          expect(pill.overlaps(tester.getRect(slot)), isFalse,
              reason: 'icon tab $i bị viên chọn "$tab" đè');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
