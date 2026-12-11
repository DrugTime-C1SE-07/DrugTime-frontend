import 'package:drugtime_mobile/app/theme/app_theme.dart';
import 'package:drugtime_mobile/app/theme/simple_mode_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kiểu chữ hiệu lực của đoạn chữ đầu tiên chứa [text].
String? _family(WidgetTester tester, String text) {
  final rich = tester
      .widgetList<RichText>(find.descendant(
          of: find.byType(MaterialApp), matching: find.byType(RichText)))
      .firstWhere((r) => r.text.toPlainText().contains(text));
  return rich.text.style?.fontFamily;
}

Widget _probe(ThemeData theme) => MaterialApp(
      theme: theme,
      home: Scaffold(
        appBar: AppBar(title: const Text('probe-appbar')),
        body: Builder(
          builder: (context) => Column(children: [
            const Text('probe-body'),
            FilledButton(onPressed: () {}, child: const Text('probe-filled')),
            TextButton(onPressed: () {}, child: const Text('probe-text')),
            const TextField(
                decoration: InputDecoration(hintText: 'probe-hint')),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(
                    title: Text('probe-dialog-title'),
                    content: Text('probe-dialog-content')),
              ),
              child: const Text('open-dialog'),
            ),
            TextButton(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('probe-snack'))),
              child: const Text('open-snack'),
            ),
          ]),
        ),
      ),
    );

void main() {
  // AC6: mọi chữ không đặt fontFamily đều ra Inter, không rơi về font máy.
  final themes = {
    'theme thường': buildAppTheme,
    'chế độ đơn giản': buildSimpleModeTheme,
  };
  for (final entry in themes.entries) {
    testWidgets('AC6: ${entry.key} dùng Inter ở mọi thành phần',
        (tester) async {
      await tester.pumpWidget(_probe(entry.value()));
      for (final t in [
        'probe-appbar',
        'probe-body',
        'probe-filled',
        'probe-text',
      ]) {
        expect(_family(tester, t), 'Inter', reason: t);
      }
      final hint = tester.widget<Text>(find.text('probe-hint'));
      final hintStyle =
          DefaultTextStyle.of(tester.element(find.text('probe-hint')))
              .style
              .merge(hint.style);
      expect(hintStyle.fontFamily, 'Inter', reason: 'hint');

      await tester.tap(find.text('open-dialog'));
      await tester.pumpAndSettle();
      expect(_family(tester, 'probe-dialog-title'), 'Inter');
      expect(_family(tester, 'probe-dialog-content'), 'Inter');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open-snack'));
      await tester.pump();
      expect(_family(tester, 'probe-snack'), 'Inter');
    });
  }
}
