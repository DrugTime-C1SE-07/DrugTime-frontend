import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/features/adherence_history/domain/entities/adherence_history.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/widgets/reminder_scene_header.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/living_banner.dart';
import 'adherence_history_test_helpers.dart';

void main() {
  testWidgets('month screen follows compact prototype summary and calendar',
      (tester) async {
    final controller = await pumpHistory(tester, FakeHistoryRepository());
    await tapHistoryMonthMenu(tester);
    await tester.pumpAndSettle();

    expect(find.byType(ReminderSceneHeader), findsOneWidget);
    expect(find.text('Tháng 10, 2026'), findsOneWidget);
    expect(find.byKey(const Key('history-month-summary')), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(LivingBanner), findsNothing);
    expect(find.byKey(const Key('history-calendar-card')), findsOneWidget);
    expect(find.text('Đủ liều'), findsOneWidget);
    expect(find.text('Có bỏ lỡ'), findsOneWidget);
    expect(find.text('Hôm nay'), findsNWidgets(2));
    expect(find.textContaining('ngày liên tục'), findsNothing);

    final day = find.byKey(const ValueKey('history-day-19'));
    await tester.ensureVisible(day);
    expect(controller.selectedDay, DateTime.utc(2026, 10, 21));
    await tester.tap(day);
    await tester.pumpAndSettle();

    expect(controller.selectedDay, DateTime.utc(2026, 10, 19));
    expect(find.text('Thứ 2, 19/10/2026'), findsOneWidget);
    expect(find.text('2/4 liều đã uống'), findsOneWidget);
  });

  testWidgets('month screen does not count early-confirmed dose as remaining',
      (tester) async {
    final repo = FakeHistoryRepository()
      ..statuses = ['da_uong']
      ..transform = (history) {
        final asOf = DateTime.utc(2026, 10, 21, 0, 30); // 07:30 +07:00
        final scheduledAt = DateTime.utc(2026, 10, 21, 1, 0); // 08:00 +07:00
        const summary = AdherenceSummary(
          total: 1,
          taken: 1,
          late: 0,
          missed: 0,
          pending: 0,
          counted: 1,
          rate: 100,
        );
        final dose = HistoryDose(
          medicationId: 7,
          medicationName: 'Metformin 500 mg',
          scheduleId: 1,
          scheduledAt: scheduledAt,
          takenAt: asOf,
          status: HistoryDoseStatus.taken,
          statusSource: 'recorded',
        );
        return AdherenceHistory(
          patientId: history.patientId,
          from: history.from,
          to: history.to,
          asOf: asOf,
          mode: history.mode,
          summary: summary,
          dates: [
            DateHistoryGroup(DateTime.utc(2026, 10, 21), summary, [dose]),
          ],
          medications: const [],
        );
      };

    await pumpHistory(tester, repo);
    await tapHistoryMonthMenu(tester);
    await tester.pumpAndSettle();

    expect(find.text('1/1 liều đã uống'), findsOneWidget);
    expect(find.textContaining('liều tới'), findsNothing);
  });
}
