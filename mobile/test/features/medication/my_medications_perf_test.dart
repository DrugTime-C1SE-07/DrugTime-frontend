import 'package:drugtime_mobile/features/medication/presentation/widgets/medication_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'medication_detail_and_edit_test.dart' show pumpApp;

void main() {
  Finder card(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(MedicationCard));

  double scaleOf(String name) => find
      .ancestor(of: card(name), matching: find.byType(AnimatedScale))
      .evaluate()
      .map((e) => (e.widget as AnimatedScale).scale)
      .first;

  testWidgets('tìm kiếm theo tên và hoạt chất, không phân biệt hoa thường',
      (tester) async {
    await pumpApp(tester);
    final search = find.byType(TextField);

    await tester.enterText(search, 'losartan');
    await tester.pump();
    expect(card('Losartan 50mg'), findsOneWidget);
    expect(card('Metformin 500mg'), findsNothing);

    await tester.enterText(search, 'HYDROCHLORIDE');
    await tester.pump();
    expect(card('Metformin 500mg'), findsOneWidget);
    expect(card('Losartan 50mg'), findsNothing);

    await tester.enterText(search, '');
    await tester.pump();
    expect(card('Losartan 50mg'), findsOneWidget);
    expect(card('Metformin 500mg'), findsOneWidget);
  });

  testWidgets('thẻ thu nhỏ ngay lúc chạm, nhả khi ngón tay kéo đi (cuộn)',
      (tester) async {
    await pumpApp(tester);
    expect(scaleOf('Losartan 50mg'), 1);

    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Losartan 50mg')));
    await tester.pump();
    expect(scaleOf('Losartan 50mg'), .97);

    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(scaleOf('Losartan 50mg'), 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
