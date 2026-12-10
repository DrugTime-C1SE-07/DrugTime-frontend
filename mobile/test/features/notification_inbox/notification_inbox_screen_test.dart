import 'package:drugtime_mobile/app/theme/app_theme.dart';
import 'package:drugtime_mobile/features/adherence_history/presentation/state/adherence_history_controller.dart';
import 'package:drugtime_mobile/features/notification_inbox/notification_inbox.dart';
import 'package:drugtime_mobile/features/notification_inbox/notification_inbox_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../adherence_history/adherence_history_test_helpers.dart';

Future<void> pumpInbox(WidgetTester tester, int count,
    {double height = 800, bool reducedMotion = false}) async {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeHistoryRepository()
    ..statuses = List.filled(count, 'cho_xac_nhan');
  final history = AdherenceHistoryController(repo, clock: () => historyNow)
    ..setPatient('one');
  addTearDown(history.dispose);
  final inbox = NotificationInboxController(MemoryInboxReadStore());
  addTearDown(inbox.dispose);
  await tester.pumpWidget(AdherenceHistoryScope(
    controller: history,
    child: NotificationInboxScope(
      controller: inbox,
      child: MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reducedMotion),
            child: child!),
        home: NotificationInboxScreen(clock: () => historyNow),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get cards => find.byWidgetPredicate((w) =>
    w is Material && '${w.key}'.contains("'inbox-") && w.key is ValueKey);

void main() {
  testWidgets('shows 10 cards, then 10 more per tap until all are shown',
      (tester) async {
    await pumpInbox(tester, 25);
    expect(cards, findsNWidgets(10));
    expect(tester.takeException(), isNull);
    // Whole first page and the button fit the 360x800 screen.
    expect(tester.getRect(cards.last).bottom, lessThanOrEqualTo(800));
    expect(tester.getRect(find.byKey(const Key('inbox-show-older'))).bottom,
        lessThanOrEqualTo(800));

    await tester.tap(find.byKey(const Key('inbox-show-older')));
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(20));

    await tester.ensureVisible(find.byKey(const Key('inbox-show-older')));
    await tester.tap(find.byKey(const Key('inbox-show-older')));
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(25));
    expect(find.byKey(const Key('inbox-show-older')), findsNothing);
  });

  testWidgets('no older button with 10 or fewer reminders', (tester) async {
    await pumpInbox(tester, 4);
    expect(cards, findsNWidgets(4));
    expect(find.byKey(const Key('inbox-show-older')), findsNothing);
  });

  testWidgets('unread card is grey, turns white without its dot when tapped',
      (tester) async {
    await pumpInbox(tester, 1, reducedMotion: true);
    Material card() => tester.widget<Material>(cards);
    expect(card().color, const Color(0xFFEEF0F3));
    expect(card().shape, isNull);
    expect(find.byKey(const Key('inbox-unread-dot')), findsOneWidget);

    await tester.tap(cards);
    await tester.pump();
    expect(card().color, Colors.white);
    expect(find.byKey(const Key('inbox-unread-dot')), findsNothing);
  });

  testWidgets('short screen keeps a readable card height and scrolls',
      (tester) async {
    await pumpInbox(tester, 12, height: 560);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(cards.first).height, greaterThanOrEqualTo(60));
  });

  testWidgets('empty inbox shows the empty message', (tester) async {
    await pumpInbox(tester, 0);
    expect(find.text('Chưa có thông báo trong 7 ngày qua'), findsOneWidget);
  });
}
