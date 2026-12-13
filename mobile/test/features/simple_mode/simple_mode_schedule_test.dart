import 'dart:async';

import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/theme/simple_mode_theme.dart';
import 'package:drugtime_mobile/core/storage/local_db/local_models.dart';
import 'package:drugtime_mobile/core/sync/schedule_sync_service.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history_failure.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/repositories/adherence_history_repository.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/screens/adherence_history_screen.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/presentation/state/medication_controller.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/pill_appearance_icon.dart';
import 'package:drugtime_mobile/features/simple_mode/data/simple_mode_store.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/screens/simple_mode_schedule_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/widgets/simple_mode_schedule_day.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2024, 3, 1, 3);
final _today = DateTime.utc(2024, 3, 1);
final _leapDay = DateTime.utc(2024, 2, 29);
const _longName = 'Metformin 500 mg tác dụng kéo dài';
const _emptySummary = AdherenceSummary(
  total: 0,
  taken: 0,
  late: 0,
  missed: 0,
  pending: 0,
  counted: 0,
  rate: null,
);

HistoryDose _dose(int id, String title, DateTime date, int utcHour,
        HistoryDoseStatus status,
        {int? scheduleId}) =>
    HistoryDose(
      medicationId: id,
      scheduleId: scheduleId ?? id,
      medicationName: title,
      scheduledAt: date.add(Duration(hours: utcHour)),
      takenAt: switch (status) {
        HistoryDoseStatus.taken ||
        HistoryDoseStatus.late =>
          date.add(Duration(hours: utcHour, minutes: 15)),
        _ => null,
      },
      status: status,
      statusSource: 'recorded',
    );

class _HistoryRepository implements AdherenceHistoryRepository {
  Object? error;
  String patient = 'one';
  final requested = <(DateTime, DateTime)>[];
  final delayed = <DateTime, Completer<void>>{};

  @override
  Future<AdherenceHistory> fetch({
    required DateTime from,
    required DateTime to,
    required HistoryMode mode,
  }) async {
    requested.add((from, to));
    final failure = error;
    final requestedPatient = patient;
    await delayed[from]?.future;
    if (failure != null) throw failure;
    final groups = [
      if (!from.isAfter(_leapDay) && !to.isBefore(_leapDay))
        DateHistoryGroup(
          _leapDay,
          const AdherenceSummary(
              total: 5,
              taken: 1,
              late: 1,
              missed: 1,
              pending: 1,
              unverified: 1,
              counted: 3,
              rate: 66.67),
          [
            _dose(1, _longName, _leapDay, 0, HistoryDoseStatus.taken),
            _dose(2, 'Thuốc đã ngừng', _leapDay, 1, HistoryDoseStatus.late),
            _dose(3, 'Thuốc C', _leapDay, 5, HistoryDoseStatus.missed),
            _dose(4, 'Thuốc D', _leapDay, 6, HistoryDoseStatus.pending),
            _dose(5, 'Thuốc E', _leapDay, 11, HistoryDoseStatus.unverified),
          ],
        ),
      if (!from.isAfter(_today) && !to.isBefore(_today))
        DateHistoryGroup(
          _today,
          const AdherenceSummary(
              total: 2,
              taken: 2,
              late: 0,
              missed: 0,
              pending: 0,
              counted: 2,
              rate: 100),
          [
            _dose(2, 'Thuốc B hôm nay', _today, 1, HistoryDoseStatus.taken),
            _dose(1, 'Thuốc A hôm nay', _today, 1, HistoryDoseStatus.taken),
          ],
        ),
    ];
    return AdherenceHistory(
      patientId: requestedPatient,
      from: from,
      to: to,
      asOf: _now,
      mode: mode,
      summary: groups.firstOrNull?.summary ?? _emptySummary,
      dates: groups,
    );
  }
}

class _UpcomingSchedules implements ScheduleRemoteDataSource {
  @override
  Future<List<LocalMedicationSchedule>> fetchSchedules({
    required String patientId,
  }) async =>
      [
        for (final (id, name, time) in [
          (6, 'Thuốc buổi chiều', '13:30:00'),
          (7, 'Thuốc buổi tối', '20:00:00'),
        ])
          LocalMedicationSchedule(
            id: id,
            patientUserId: patientId,
            userMedicationId: id,
            medicationId: id,
            medicationName: name,
            quantityPerDose: '1',
            dosesPerDay: 1,
            intakeTime: time,
            daysOfWeek: const [5],
            reminderEnabled: true,
            effectiveFrom: DateTime.utc(2024),
            serverSyncedAt: DateTime.utc(2024),
          ),
      ];
}

void _viewport(WidgetTester tester, {double width = 375, double height = 812}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
}

Future<AdherenceHistoryController> _pumpSchedule(
  WidgetTester tester,
  _HistoryRepository repository, {
  double width = 375,
  double scale = 1,
}) async {
  _viewport(tester, width: width);
  final controller = AdherenceHistoryController(repository,
      clock: () => _now, scheduleSource: _UpcomingSchedules())
    ..setPatient('one');
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    AdherenceHistoryScope(
      controller: controller,
      child: MaterialApp(
        theme: buildSimpleModeTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: SimpleModeScheduleScreen(active: true)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('stopping hides only future unconfirmed doses', (tester) async {
    final medication = sampleMedications.first.copyWith(id: '1');
    final controller =
        MedicationController(InMemoryMedicationRepository(seed: [medication]));
    addTearDown(controller.dispose);
    await controller.load();
    final schedule = controller.medications.single.schedules.first.id;
    await tester.pumpWidget(MedicationScope(
      controller: controller,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SimpleModeScheduleDay(now: _now, doses: [
              _dose(1, 'Đã đến giờ', _today, 2, HistoryDoseStatus.pending,
                  scheduleId: schedule),
              _dose(1, 'Chưa đến giờ', _today, 4, HistoryDoseStatus.pending,
                  scheduleId: schedule),
              _dose(1, 'Đã xác nhận sớm', _today, 5, HistoryDoseStatus.taken,
                  scheduleId: schedule),
            ]),
          ),
        ),
      ),
    ));
    expect(find.text('Chưa đến giờ'), findsOneWidget);
    await controller.setStopped(medication.id, true);
    await tester.pumpAndSettle();
    expect(find.text('Chưa đến giờ'), findsNothing);
    expect(find.text('Đã đến giờ'), findsOneWidget);
    expect(find.text('Đã xác nhận sớm'), findsOneWidget);
  });
  testWidgets(
      'today and past-day rows follow saved appearance by medication ID',
      (tester) async {
    final first = sampleMedications.first
        .copyWith(id: '1')
        .withAppearance(PillShape.capsule, PillColor.red);
    final second = first
        .copyWith(id: '2')
        .withAppearance(PillShape.softgel, PillColor.blue);
    final controller = MedicationController(
        InMemoryMedicationRepository(seed: [first, second]));
    addTearDown(controller.dispose);
    await controller.load();
    final firstSchedules =
        controller.medications.firstWhere((m) => m.id == first.id).schedules;
    final secondSchedules =
        controller.medications.firstWhere((m) => m.id == second.id).schedules;
    for (final day in [_today, _leapDay]) {
      await tester.pumpWidget(MedicationScope(
          controller: controller,
          child: MaterialApp(
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: SimpleModeScheduleDay(
            now: day == _today ? _now : null,
            doses: [
              _dose(1007, first.name, day, 0, HistoryDoseStatus.taken,
                  scheduleId: firstSchedules.first.id),
              _dose(1007, first.name, day, 1, HistoryDoseStatus.missed,
                  scheduleId: secondSchedules.first.id),
              _dose(1007, first.name, day, 6, HistoryDoseStatus.pending,
                  scheduleId: firstSchedules.last.id),
            ],
          ))))));
      expect(
          tester
              .widgetList<PillAppearanceTile>(find.byType(PillAppearanceTile))
              .map((tile) => (tile.shape, tile.color)),
          [
            (PillShape.capsule, PillColor.red),
            (PillShape.softgel, PillColor.blue),
            (PillShape.capsule, PillColor.red),
          ]);
    }
    await controller.update(
        first, first.withAppearance(PillShape.roundTablet, PillColor.pink));
    await tester.pumpAndSettle();
    expect(
        tester
            .widgetList<PillAppearanceTile>(find.byType(PillAppearanceTile))
            .map((tile) => tile.color),
        [PillColor.pink, PillColor.blue, PillColor.pink]);
  });
  testWidgets(
      'today groups distinct doses at the same hour and shows upcoming states',
      (tester) async {
    await _pumpSchedule(tester, _HistoryRepository());
    expect(find.text('Lịch uống thuốc'), findsOneWidget);
    expect(find.text('08:00'), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('Thuốc A hôm nay')).dy,
        lessThan(tester.getTopLeft(find.text('Thuốc B hôm nay')).dy));
    for (final label in [
      'Buổi sáng',
      'Buổi chiều',
      'Buổi tối',
      'Tiếp theo',
      'Chưa đến'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'week crosses months and leap day opens the same detail from either view',
      (tester) async {
    final repository = _HistoryRepository();
    await _pumpSchedule(tester, repository);
    await _tapText(tester, '7 ngày qua');
    expect(repository.requested.last, (DateTime.utc(2024, 2, 23), _leapDay));
    expect(find.text('Đã uống 2/5 liều'), findsOneWidget);
    final lastDay = find.byKey(ValueKey(DateTime.utc(2024, 2, 23)));
    await tester.scrollUntilVisible(lastDay, 220);
    await tester.pumpAndSettle();
    expect(lastDay.hitTestable(), findsOneWidget);
    for (final label in [
      'Lịch uống thuốc',
      'Hôm nay',
      '7 ngày qua',
      'Xem lịch tháng'
    ]) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    final lastDayPosition = tester.getTopLeft(lastDay);
    await tester.tap(lastDay);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch sử dùng thuốc'), findsOneWidget);
    await _tapText(tester, 'Quay lại');
    expect(tester.getTopLeft(lastDay), lastDayPosition);
    final leapDay = find.byKey(ValueKey(_leapDay));
    await tester.scrollUntilVisible(leapDay, -220);
    await tester.ensureVisible(leapDay);
    await tester.pumpAndSettle();
    await tester.tap(leapDay);
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Thuốc đã ngừng'), findsOneWidget);
    for (final label in [
      'Đã uống',
      'Uống trễ',
      'Bỏ lỡ',
      'Chờ xác nhận',
      'Chưa xác minh'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Tiếp theo'), findsNothing);
    await _tapText(tester, 'Quay lại');
    await tester.scrollUntilVisible(find.text('Xem lịch tháng'), -220);
    await _tapText(tester, 'Xem lịch tháng');
    expect(find.text('Tháng 3/2024'), findsOneWidget);
    final next = find.descendant(
        of: find.byTooltip('Tháng sau'), matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    await tester.tap(find.byKey(ValueKey(DateTime.utc(2024, 3, 2))));
    await tester.pumpAndSettle();
    expect(find.text('Lịch tháng'), findsOneWidget);
    await tester.tap(find.byTooltip('Tháng trước'));
    await tester.pumpAndSettle();
    expect(repository.requested.last, (DateTime.utc(2024, 2, 1), _leapDay));
    expect(tester.getSize(leapDay).width, greaterThanOrEqualTo(48));
    expect(
        tester.getSemantics(leapDay).label, 'Thứ 5, 29/02/2024, Có liều bỏ lỡ');
    expect(tester.widget<Semantics>(leapDay).properties.enabled, isTrue);
    expect(tester.widget<Semantics>(leapDay).properties.selected, isFalse);
    await tester.tap(leapDay);
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Thuốc đã ngừng'), findsOneWidget);
    await _tapText(tester, 'Quay lại');
    expect(find.text('Tháng 2/2024'), findsOneWidget);
    expect(tester.widget<Semantics>(leapDay).properties.selected, isTrue);
    await tester.tap(find.byKey(ValueKey(DateTime.utc(2024, 2, 28))));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch sử dùng thuốc'), findsOneWidget);
    await _tapText(tester, 'Quay lại');
    await _tapText(tester, 'Tháng sau');
    expect(find.text('Tháng 3/2024'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'failed load retries, and revoke closes both month and detail routes',
      (tester) async {
    final repository = _HistoryRepository();
    final controller = await _pumpSchedule(tester, repository);
    repository.error = const HistoryFailure(HistoryFailureKind.network);
    await _tapText(tester, 'Xem lịch tháng');
    expect(find.text('Không kết nối được. Vui lòng kiểm tra mạng và thử lại.'),
        findsOneWidget);
    repository.error = null;
    await _tapText(tester, 'Thử lại');
    await tester.tap(find.byTooltip('Tháng trước'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(_leapDay)));
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsOneWidget);
    controller.revoke();
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsNothing);
    expect(find.text('Lịch tháng'), findsNothing);
    expect(find.text('Bạn cần đồng ý xử lý dữ liệu sức khỏe để xem lịch sử.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'late result from an older month cannot populate the selected month',
      (tester) async {
    final repository = _HistoryRepository();
    await _pumpSchedule(tester, repository);
    final pending =
        repository.delayed[DateTime.utc(2024, 2)] = Completer<void>();
    await _tapText(tester, 'Xem lịch tháng');
    await tester.tap(find.byTooltip('Tháng trước'));
    await tester.pumpAndSettle();
    expect(find.text('Đang tải lịch uống thuốc…'), findsOneWidget);
    await tester.tap(find.byTooltip('Tháng trước'));
    await tester.pumpAndSettle();
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Tháng 1/2024'), findsOneWidget);
    expect(find.byKey(ValueKey(_leapDay)), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      '320 wide at 200 percent uses legible week lists and wraps dose labels',
      (tester) async {
    await _pumpSchedule(tester, _HistoryRepository(), width: 320, scale: 2);
    await _tapText(tester, 'Xem lịch tháng');
    // Danh sách tuần dựng lười: cuộn tới khi dựng thay vì giả định nằm trong màn hình.
    await tester.scrollUntilVisible(find.text('Tuần 1'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Tuần 1'), findsOneWidget);
    final day = find.byKey(ValueKey(_today));
    await tester.drag(find.byType(Scrollable), const Offset(0, -400));
    await tester.pumpAndSettle();
    final size = tester.getSize(day);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    expect(day.hitTestable(), findsOneWidget);
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.byType(SimpleModeScheduleDay), findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      if (text.data?.isNotEmpty ?? false) {
        expect(text.style?.fontSize, greaterThanOrEqualTo(18),
            reason: text.data);
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('AppShell keeps Hồ sơ and switches the real Lịch tab by mode',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    _viewport(tester);
    final mode =
        SimpleModeController(store: SharedPreferencesSimpleModeStore());
    addTearDown(mode.dispose);
    await mode.load();
    await mode.setEnabled(true);
    final auth = AuthController(InMemoryAuthRepository(
      initialSession: AuthSession(
          userId: 'one',
          accessToken: 'widget-test',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
          profileComplete: true),
      simulatedDelay: Duration.zero,
    ));
    addTearDown(auth.dispose);
    await tester.pumpWidget(DrugTimeApp(
      authController: auth,
      simpleModeController: mode,
      adherenceHistoryRepository: _HistoryRepository(),
      medicationRepository: InMemoryMedicationRepository(),
      clock: () => _now,
    ));
    await tester.pumpAndSettle();
    final simpleNav = find.byKey(const Key('simple-mode-navigation'));
    expect(find.descendant(of: simpleNav, matching: find.text('Hồ sơ')),
        findsOneWidget);
    await tester
        .tap(find.descendant(of: simpleNav, matching: find.text('Lịch')));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleModeScheduleScreen), findsOneWidget);
    expect(find.text('Xem lịch tháng'), findsOneWidget);
    await mode.setEnabled(false);
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((widget) =>
        widget is NavigationDestination && widget.label == 'Lịch nhắc'));
    await tester.pumpAndSettle();
    expect(find.byType(AdherenceHistoryScreen), findsOneWidget);
    expect(find.byType(SimpleModeScheduleScreen), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
