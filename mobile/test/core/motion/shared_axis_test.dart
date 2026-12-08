import 'package:drugtime_mobile/core/motion/shared_axis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home, {bool reduceMotion = false}) => MaterialApp(
      theme: ThemeData(pageTransitionsTheme: sharedAxisPageTransitionsTheme),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: home,
    );

class _Counter extends StatefulWidget {
  const _Counter(this.label);
  final String label;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;
  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: () => setState(() => count++),
          child: Text('${widget.label} $count'),
        ),
      );
}

double _dx(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder).dx -
    tester.getTopLeft(find.byType(Scaffold).first).dx;

void main() {
  testWidgets('push and pop use the shared-axis slide and fade (AC9)',
      (tester) async {
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('second')))),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pump();
    // Đầu chuyển cảnh: trang mới đang mờ dần vào và còn lệch phải.
    await tester.pump(sharedAxisDuration * .1);
    final opacity = tester
        .widgetList<Opacity>(find.ancestor(
            of: find.text('second'), matching: find.byType(Opacity)))
        .first
        .opacity;
    expect(opacity, inExclusiveRange(0, 1));
    final transform = tester
        .widgetList<Transform>(find.ancestor(
            of: find.text('second'), matching: find.byType(Transform)))
        .first;
    expect(transform.transform.getTranslation().x, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);

    Navigator.of(tester.element(find.text('second'))).pop();
    await tester.pump();
    await tester.pump(sharedAxisDuration * .5);
    expect(find.text('second'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
  });

  testWidgets('sharedAxisRoute returns a typed result', (tester) async {
    bool? result;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result = await Navigator.of(context).push(
              sharedAxisRoute<bool>(
                  builder: (context) => Scaffold(
                      body: TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('done'))))),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('done'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('reduce motion shows the new page without a slide (AC10)',
      (tester) async {
    await tester.pumpWidget(_app(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('second')))),
            child: const Text('open'),
          ),
        ),
      ),
      reduceMotion: true,
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(sharedAxisDuration * .5);
    final opacities = tester.widgetList<Opacity>(
        find.ancestor(of: find.text('second'), matching: find.byType(Opacity)));
    expect(opacities.every((o) => o.opacity == 1), isTrue);
  });

  group('SharedAxisTabSwitcher (AC8, AC10)', () {
    Widget switcher(int index, {bool reduceMotion = false}) => _app(
          Scaffold(
            body: SharedAxisTabSwitcher(index: index, children: const [
              _Counter('home'),
              _Counter('meds'),
              _Counter('profile'),
            ]),
          ),
          reduceMotion: reduceMotion,
        );

    testWidgets('animates between tabs and keeps each tab state',
        (tester) async {
      await tester.pumpWidget(switcher(0));
      await tester.tap(find.text('home 0'));
      await tester.pump();
      expect(find.text('home 1'), findsOneWidget);

      await tester.pumpWidget(switcher(1));
      await tester.pump(sharedAxisDuration * .5);
      // Mid-switch: both tabs are on stage, the new one offset to the right.
      expect(find.text('home 1'), findsOneWidget);
      expect(find.text('meds 0'), findsOneWidget);
      expect(_dx(tester, find.text('meds 0')), greaterThan(0));
      await tester.pumpAndSettle();
      expect(find.text('home 1'), findsNothing); // offstage
      expect(find.text('meds 0'), findsOneWidget);

      await tester.pumpWidget(switcher(0));
      await tester.pumpAndSettle();
      expect(find.text('home 1'), findsOneWidget,
          reason: 'state survives the round trip');
    });

    testWidgets('only the current tab receives taps', (tester) async {
      await tester.pumpWidget(switcher(0));
      await tester.pumpWidget(switcher(2));
      await tester.pump(sharedAxisDuration * .2);
      await tester.tap(find.text('home 0'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.pumpWidget(switcher(0));
      await tester.pumpAndSettle();
      expect(find.text('home 0'), findsOneWidget);
    });

    testWidgets('reduce motion switches immediately', (tester) async {
      await tester.pumpWidget(switcher(0, reduceMotion: true));
      await tester.pumpWidget(switcher(1, reduceMotion: true));
      await tester.pump();
      expect(find.text('home 0'), findsNothing);
      expect(find.text('meds 0'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('SharedAxisTabSwitcher swipe', () {
    late ValueNotifier<double> swipe;
    late List<int> swiped;
    late WidgetTester tester_;

    Future<void> pumpSwiper(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      swipe = ValueNotifier(0);
      addTearDown(swipe.dispose);
      swiped = [];
      var index = 0;
      await tester.pumpWidget(_app(StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: SharedAxisTabSwitcher(
            index: index,
            swipe: swipe,
            swipeTarget: (i, dir) =>
                i + dir < 0 || i + dir > 2 ? null : i + dir,
            onSwiped: (i) {
              swiped.add(i);
              setState(() => index = i);
            },
            children: const [
              _Counter('home'),
              _Counter('meds'),
              _Counter('profile'),
            ],
          ),
        ),
      )));
    }

    Future<void> drag(TestGesture g, double dx, {int steps = 10}) async {
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(dx / steps, 0));
        await tester_.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets(
        'trang đi theo tay; giữ tay thì đứng yên; kéo ít thả chậm thì bật về',
        (tester) async {
      tester_ = tester;
      await pumpSwiper(tester);
      final gesture = await tester.startGesture(const Offset(300, 400));
      await drag(gesture, -80);
      final held = swipe.value;
      expect(held, inExclusiveRange(.05, .35),
          reason: 'đi theo tay, chưa chốt');
      await tester.pump(const Duration(seconds: 1)); // vẫn giữ tay
      expect(swipe.value, held, reason: 'không tự chạy khi đang giữ');
      expect(swiped, isEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(swiped, isEmpty, reason: 'dưới 35% và thả chậm: bật về');
      expect(swipe.value, 0);
      expect(find.text('home 0'), findsOneWidget);
    });

    testWidgets(
        'kéo quá 35% rồi thả: sang tab kế; kéo ngược lại dưới ngưỡng: bật về',
        (tester) async {
      tester_ = tester;
      await pumpSwiper(tester);
      final first = await tester.startGesture(const Offset(350, 400));
      await drag(first, -200);
      await tester
          .pump(const Duration(milliseconds: 200)); // dừng tay trước khi thả
      await first.up();
      await tester.pumpAndSettle();
      expect(swiped, [1]);
      expect(find.text('meds 0'), findsOneWidget);

      final second = await tester.startGesture(const Offset(350, 400));
      await drag(second, -200);
      await drag(second, 160); // đổi ý, kéo ngược về
      await tester.pump(const Duration(milliseconds: 200));
      await second.up();
      await tester.pumpAndSettle();
      expect(swiped, [1], reason: 'đổi ý giữa chừng thì ở lại tab cũ');
      expect(swipe.value, 0);
    });

    testWidgets('kéo chủ yếu theo chiều dọc không chuyển tab', (tester) async {
      tester_ = tester;
      await pumpSwiper(tester);
      final gesture = await tester.startGesture(const Offset(300, 300));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-6, 20));
        await tester.pump(const Duration(milliseconds: 16));
        expect(swipe.value, 0, reason: 'kéo dọc không làm trang lệch ngang');
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(swiped, isEmpty);
      expect(swipe.value, 0);
    });

    testWidgets('kéo dài gần hết màn vẫn chỉ sang một tab', (tester) async {
      await pumpSwiper(tester);
      final gesture = await tester.startGesture(const Offset(390, 400));
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester
          .pump(const Duration(milliseconds: 200)); // dừng tay trước khi thả
      await gesture.up();
      await tester.pumpAndSettle();
      expect(swiped, [1], reason: 'kéo gần hết màn vẫn chỉ sang một tab');
      expect(find.text('meds 0'), findsOneWidget);
      expect(find.text('home 0'), findsNothing);
    });

    testWidgets('lướt nhanh quãng ngắn cũng sang tab kế', (tester) async {
      await pumpSwiper(tester);
      await tester.flingFrom(
          const Offset(300, 400), const Offset(-60, 0), 1200);
      await tester.pumpAndSettle();
      expect(swiped, [1]);
    });

    testWidgets('không có tab phía trước: kéo nặng dần rồi bật về',
        (tester) async {
      await pumpSwiper(tester);
      final gesture = await tester.startGesture(const Offset(50, 400));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(300, 0));
      await tester.pump();
      expect(swipe.value, inInclusiveRange(-.15, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(swiped, isEmpty);
      expect(swipe.value, 0);
    });
  });

  group('SpringSlidePageRoute', () {
    test('lò xo: đi ngay từ đầu, nảy quá đích chút ít rồi về đúng 1', () {
      final c = springSlideCurve;
      expect(c.transform(0), 0);
      expect(c.transform(1), 1);
      expect(c.transform(.1), greaterThan(.2), reason: 'không chậm ở đầu');
      final peak = [for (var i = 1; i < 100; i++) c.transform(i / 100)]
          .reduce((a, b) => a > b ? a : b);
      expect(peak, inInclusiveRange(1.005, 1.04), reason: 'nảy nhẹ');
      expect((c.transform(.99) - 1).abs(), lessThan(.005),
          reason: 'không giật ở khung cuối');
    });

    Future<void> push(WidgetTester tester, {bool reduceMotion = false}) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(
          Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(context).push(
                          SpringSlidePageRoute<void>(
                              builder: (_) =>
                                  const Scaffold(body: Text('detail')))),
                      child: const Text('list')))),
          reduceMotion: reduceMotion));
      await tester.tap(find.text('list'));
      await tester.pump();
    }

    testWidgets('trang mới trượt từ mép phải, trang cũ lùi sang trái',
        (tester) async {
      await push(tester);
      await tester.pump(const Duration(milliseconds: 60));
      final detail = tester.getTopLeft(find.text('detail')).dx;
      final list = tester.getTopLeft(find.text('list')).dx;
      expect(detail, inExclusiveRange(0, 400));
      expect(list, lessThan(0), reason: 'trang cũ lùi theo cùng lò xo');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('detail')).dx, 0);
    });

    testWidgets('giảm chuyển động: không trượt', (tester) async {
      await push(tester, reduceMotion: true);
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopLeft(find.text('detail')).dx, 0);
    });
  });
}
