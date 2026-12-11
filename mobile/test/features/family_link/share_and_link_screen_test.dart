import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/features/family_link/presentation/screens/share_and_link_screen.dart';
import 'package:drugtime_mobile/features/simple_mode/data/simple_mode_store.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';

SimpleModeController narrowSimpleProfileMode(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 740);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final controller = SimpleModeController(store: MemorySimpleModeStore(true));
  addTearDown(controller.dispose);
  return controller;
}

Future<Widget> simpleProfileTestView(WidgetTester tester, Widget child) async {
  final controller = narrowSimpleProfileMode(tester);
  await controller.load();
  return SimpleModeScope(controller: controller, child: child);
}

void main() {
  for (final entry in [
    (const Key('share-own-qr'), AppRoutes.familyMyCode),
    (const Key('share-scan-qr'), AppRoutes.familyScanCode),
    (const Key('share-invite-link'), AppRoutes.familyShareLink),
  ]) {
    testWidgets('${entry.$1} opens the existing route and returns',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: const ShareAndLinkScreen(),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) =>
                Scaffold(appBar: AppBar(title: Text(settings.name!)))),
      ));
      await tester.tap(find.byKey(entry.$1));
      await tester.pumpAndSettle();
      expect(find.text(entry.$2), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Mời người thân'), findsOneWidget);
    });
  }

  testWidgets('options remain accessible with larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: child!),
        home: const ShareAndLinkScreen()));
    await tester.scrollUntilVisible(
        find.byKey(const Key('share-invite-link')), 200);
    expect(find.byKey(const Key('share-invite-link')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Simple Mode displays all sharing options at 18 px or larger',
      (tester) async {
    await tester.pumpWidget(await simpleProfileTestView(
        tester, const MaterialApp(home: ShareAndLinkScreen())));
    for (final label in [
      'Hiện mã QR của bạn',
      'Quét mã QR người thân',
      'Gửi link mời',
    ]) {
      final title = find.text(label);
      await tester.scrollUntilVisible(title, 150);
      expect(
          tester.widget<Text>(title).style?.fontSize, greaterThanOrEqualTo(18));
    }
    expect(tester.takeException(), isNull);
  });
}
