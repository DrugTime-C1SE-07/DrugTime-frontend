// Sheet khai hạn chế ăn uống và khẩu vị (adhoc-20261209-dumi-dietary-picker-ui, AC1–AC3, AC5–AC7).
import 'package:drugtime_mobile/features/meal_suggestion/domain/entities/meal_suggestion.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/state/dietary_session.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/widgets/dietary_pickers.dart';
import 'package:drugtime_mobile/features/meal_suggestion/presentation/widgets/dietary_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String k) => find.byKey(ValueKey(k));

class _Harness {
  _Harness([DietarySession? session])
      : session = session ?? DietarySession.isolated();

  final DietarySession session;
  final answers = <DietaryAnswer>[];

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: tester.view.physicalSize / tester.view.devicePixelRatio,
            textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: DietarySheet(
                  session: session, showTitle: false, onSubmit: answers.add),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }
}

bool submitEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(key('dietary-submit')).onPressed != null;

Future<void> tapKey(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.pumpAndSettle();
  await tester.tap(key(k));
  await tester.pumpAndSettle();
}

Future<void> openCustom(WidgetTester tester) async {
  final chip = find.byType(DietaryAddChip).first;
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

bool chipSelected(WidgetTester tester, String k) =>
    tester.widget<DietaryPickChip>(key(k)).selected;

void main() {
  testWidgets('T1: nút tắt khi chưa chọn; "Không có" gửi none (AC1)',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    expect(submitEnabled(tester), isFalse);
    expect(key('dietary-hint'), findsOneWidget);

    await tester.tap(find.text('Không có'));
    await tester.pumpAndSettle();
    expect(submitEnabled(tester), isTrue);
    await tapKey(tester, 'dietary-submit');
    expect(h.answers, hasLength(1));
    expect(h.answers.single.restrictions!.none, isTrue);
    expect(h.answers.single.preferences, isEmpty);
  });

  testWidgets('T2: "Có" cần ít nhất 1 chip; gửi đúng thứ tự chọn (AC2)',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tapKey(tester, 'dietary-mode-list');
    expect(submitEnabled(tester), isFalse);
    expect(find.text('Chọn ít nhất 1 món bạn cần kiêng.'), findsOneWidget);

    await tapKey(tester, 'chip-Ăn chay');
    await tapKey(tester, 'chip-Ít muối');
    expect(find.text('2/10'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await tapKey(tester, 'dietary-submit');
    expect(h.answers.single.restrictions!.items, ['Ăn chay', 'Ít muối']);

    // Chạm lại thì bỏ chọn.
    await tapKey(tester, 'chip-Ăn chay');
    expect(chipSelected(tester, 'chip-Ăn chay'), isFalse);
  });

  testWidgets('T3: "＋ Khác" thêm mục tự nhập, không thêm bản trùng (AC3)',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tapKey(tester, 'dietary-mode-list');
    await openCustom(tester);

    await tester.enterText(key('restriction-input'), '  Kiêng nấm ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(key('chip-kiêng nấm'), findsOneWidget);

    // Trùng mục vừa nhập (khác hoa thường) → không thêm.
    await tester.enterText(key('restriction-input'), 'KIÊNG NẤM');
    await tapKey(tester, 'restriction-add');
    // Trùng nhãn có sẵn → chọn chip có sẵn.
    await tester.enterText(key('restriction-input'), 'ăn chay');
    await tapKey(tester, 'restriction-add');
    expect(chipSelected(tester, 'chip-Ăn chay'), isTrue);

    await tapKey(tester, 'dietary-submit');
    expect(h.answers.single.restrictions!.items, ['Kiêng nấm', 'Ăn chay']);

    // Bỏ mục tự nhập bằng ×.
    await tapKey(tester, 'chip-kiêng nấm');
    expect(key('chip-kiêng nấm'), findsNothing);
  });

  testWidgets(
      'T5: đủ 5 khẩu vị thì không thêm, đếm 5/5; hạn chế tối đa 10 (AC5)',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await tester.tap(find.text('Không có'));
    await tester.pumpAndSettle();
    for (final p in kPreferencePresets.take(6)) {
      await tapKey(tester, 'chip-${p.label}');
    }
    expect(find.text('5/5'), findsOneWidget);
    expect(
        chipSelected(tester, 'chip-${kPreferencePresets[5].label}'), isFalse);
    await tapKey(tester, 'dietary-submit');
    expect(h.answers.single.preferences,
        kPreferencePresets.take(5).map((p) => p.label).toList());

    // Hạn chế: 8 chip có sẵn + 3 tự nhập → dừng ở 10.
    await tapKey(tester, 'dietary-mode-list');
    for (final p in kRestrictionPresets) {
      await tapKey(tester, 'chip-${p.label}');
    }
    await openCustom(tester);
    for (final extra in ['Kiêng nấm', 'Kiêng trứng', 'Kiêng đậu']) {
      await tester.enterText(key('restriction-input'), extra);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(find.text('10/10'), findsOneWidget);
    expect(key('chip-kiêng đậu'), findsNothing);
  });

  testWidgets('T6: mở lại với session có sẵn hiện đúng lựa chọn (AC6)',
      (tester) async {
    final session = DietarySession.isolated()
      ..restrictions = const DietaryDeclaration.items(['ăn chay', 'Kiêng nấm'])
      ..preferences = const ['Ít cay'];
    final h = _Harness(session);
    await h.pump(tester);
    expect(tester.widget<DietaryChoiceCard>(key('dietary-mode-list')).selected,
        isTrue);
    expect(chipSelected(tester, 'chip-Ăn chay'), isTrue);
    expect(chipSelected(tester, 'chip-kiêng nấm'), isTrue);
    expect(chipSelected(tester, 'chip-Ít cay'), isTrue);
    expect(submitEnabled(tester), isTrue);
    await tapKey(tester, 'dietary-submit');
    expect(h.answers.single.restrictions!.items, ['Ăn chay', 'Kiêng nấm']);
    expect(h.answers.single.preferences, ['Ít cay']);
  });

  testWidgets('T7: màn 360×640, chữ 1.3, mở ô Khác: không tràn, thấy nút (AC7)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = _Harness();
    await h.pump(tester, textScale: 1.3);
    await tapKey(tester, 'dietary-mode-list');
    await openCustom(tester);
    expect(tester.takeException(), isNull);
    final button = tester.getRect(key('dietary-submit'));
    expect(button.bottom, lessThanOrEqualTo(640));
    expect(button.top, greaterThanOrEqualTo(0));
    expect(key('restriction-input'), findsOneWidget);
  });
}
