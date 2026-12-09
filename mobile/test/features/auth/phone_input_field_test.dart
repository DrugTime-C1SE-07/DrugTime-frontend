import 'package:drugtime_mobile/features/auth/presentation/widgets/phone_input_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Task adhoc-20261115-pill-mascot-redesign, P16: cờ Việt Nam trước mã +84.
void main() {
  testWidgets('hiện cờ Việt Nam, không hiện +84, có nhãn Việt Nam',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: PhoneInputField(controller: controller),
        ),
      ),
    ));

    final flag = find.byType(VietnamFlag);
    expect(flag, findsOneWidget);
    expect(find.text('+84'), findsNothing);
    expect(find.bySemanticsLabel('Việt Nam'), findsOneWidget);

    final flagRect = tester.getRect(flag);
    expect(flagRect.size, const Size(22, 15));
    semantics.dispose();
  });
}
